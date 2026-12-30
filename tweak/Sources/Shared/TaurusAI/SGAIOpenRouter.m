// OAuth with PKCE. OpenRouter sends the browser back to an https page or to this device, and to no app's own scheme, so
// the app listens on 127.0.0.1 while the page is open. Nothing off the phone can reach that, the path is a random one, and
// the code that arrives is of no use without the verifier, which never leaves the app but for the exchange.
#import <AuthenticationServices/AuthenticationServices.h>
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <arpa/inet.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "SGAIOpenRouter.h"

static NSString *base64URL(NSData *data) {
    NSString *text = [data base64EncodedStringWithOptions:0];
    text = [[text stringByReplacingOccurrencesOfString:@"+" withString:@"-"] stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    return [text stringByReplacingOccurrencesOfString:@"=" withString:@""];
}

static NSString *randomText(void) {
    NSMutableData *bytes = [NSMutableData dataWithLength:32];
    if (SecRandomCopyBytes(kSecRandomDefault, bytes.length, bytes.mutableBytes) != errSecSuccess) return nil;
    return base64URL(bytes);
}

static NSString *challengeFor(NSString *verifier) {
    NSData *text = [verifier dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *digest = [NSMutableData dataWithLength:CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(text.bytes, (CC_LONG)text.length, digest.mutableBytes);
    return base64URL(digest);
}

@interface SGAIOpenRouterLogin : NSObject <ASWebAuthenticationPresentationContextProviding>
@property (nonatomic, copy) void (^done)(NSString *key, NSString *problem);
@end

@implementation SGAIOpenRouterLogin {
    ASWebAuthenticationSession *_page;
    dispatch_source_t _listener;
    in_port_t _port;   // network order; 0 until there is one
    NSString *_verifier, *_path;
    BOOL _over;
}

- (void)start {
    _verifier = randomText();
    _path = [@"/" stringByAppendingString:randomText() ?: @""];
    if (!_verifier || _path.length < 2 || ![self listen]) {
        [self finish:nil problem:@"The sign-in could not be started. Try again."];
        return;
    }
    NSURLComponents *address = [NSURLComponents componentsWithString:@"https://openrouter.ai/auth"];
    address.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"callback_url" value:[NSString stringWithFormat:@"http://127.0.0.1:%d%@", ntohs(_port), _path]],
        [NSURLQueryItem queryItemWithName:@"code_challenge" value:challengeFor(_verifier)],
        [NSURLQueryItem queryItemWithName:@"code_challenge_method" value:@"S256"],
    ];
    __weak typeof(self) weakSelf = self;
    // The scheme is never used: the way back is the listener's.
    _page = [[ASWebAuthenticationSession alloc] initWithURL:address.URL callbackURLScheme:@"taurus-ai" completionHandler:^(NSURL *url, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf finish:nil problem:nil]; });
    }];
    _page.presentationContextProvider = self;
    // iOS takes a listener away from an app that sleeps, as it does while the listener looks up a code in Mail.
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(listen) name:UIApplicationDidBecomeActiveNotification object:nil];
    if (![_page start]) [self finish:nil problem:@"The sign-in page could not be opened."];
}

- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
    return SGTopController().view.window ?: [UIWindow new];
}

#pragma mark - the way back

- (void)stopListening {
    if (_listener) dispatch_source_cancel(_listener);
    _listener = nil;
}

// On the port it had before, once it had one.
- (BOOL)listen {
    [self stopListening];
    if (_over) return NO;
    int server = socket(AF_INET, SOCK_STREAM, 0);
    if (server < 0) return NO;
    int yes = 1;
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    setsockopt(server, SOL_SOCKET, SO_REUSEPORT, &yes, sizeof yes);
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_port = _port;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t length = sizeof address;
    if (bind(server, (struct sockaddr *)&address, sizeof address) != 0 || listen(server, 8) != 0 || getsockname(server, (struct sockaddr *)&address, &length) != 0) {
        SGLog(@"taurus ai: no listener for the sign-in (%d)", errno);
        close(server);
        return NO;
    }
    _port = address.sin_port;
    _listener = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)server, 0, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    __weak typeof(self) weakSelf = self;
    NSString *path = _path;
    dispatch_source_set_event_handler(_listener, ^{
        int client = accept(server, NULL, NULL);
        if (client < 0) return;
        NSString *code = codeFrom(client, path);
        close(client);
        if (code) dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf exchange:code]; });
    });
    dispatch_source_set_cancel_handler(_listener, ^{ close(server); });
    dispatch_resume(_listener);
    return YES;
}

// Reads one request and answers it. nil for anything but the way back, a favicon for one.
static NSString *codeFrom(int client, NSString *path) {
    struct timeval wait = {.tv_sec = 5};
    int yes = 1;
    setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof wait);
    setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
    NSMutableData *request = [NSMutableData data];
    NSData *newline = [@"\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    char buffer[2048];
    while (request.length < 16384 && [request rangeOfData:newline options:0 range:NSMakeRange(0, request.length)].location == NSNotFound) {
        ssize_t got = recv(client, buffer, sizeof buffer, 0);
        if (got <= 0) break;
        [request appendBytes:buffer length:(NSUInteger)got];
    }
    NSString *text = [[NSString alloc] initWithData:request encoding:NSISOLatin1StringEncoding];
    NSArray<NSString *> *line = [[text componentsSeparatedByString:@"\r\n"].firstObject componentsSeparatedByString:@" "];
    NSURLComponents *asked = line.count > 1 && [line[0] isEqualToString:@"GET"] ? [NSURLComponents componentsWithString:line[1]] : nil;
    NSString *code = nil;
    if ([asked.path isEqualToString:path]) {
        for (NSURLQueryItem *item in asked.queryItems) {
            if ([item.name isEqualToString:@"code"] && item.value.length) code = item.value;
        }
    }
    NSString *page = code ? @"<!doctype html><meta name=viewport content='width=device-width'><body style='background:#000;color:#fff;font:17px -apple-system;text-align:center;padding-top:40vh'>Signed in. Back to Taurus AI…"
                          : @"<!doctype html><title>Taurus AI</title>";
    NSData *body = [page dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *reply = [[[NSString stringWithFormat:@"HTTP/1.1 %@\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %lu\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
                              code ? @"200 OK" : @"404 Not Found", (unsigned long)body.length] dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [reply appendData:body];
    send(client, reply.bytes, reply.length, 0);
    return code;
}

#pragma mark - the key

- (void)exchange:(NSString *)code {
    if (_over || !_verifier) return;
    NSString *verifier = _verifier;
    _verifier = nil;   // one code, one exchange
    // Closing the page ends in its handler, which must not end the sign-in now.
    ASWebAuthenticationSession *page = _page;
    _page = nil;
    [self stopListening];
    [page cancel];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://openrouter.ai/api/v1/auth/keys"]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 20;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"code": code, @"code_verifier": verifier, @"code_challenge_method": @"S256"} options:0 error:nil];
    NSURLSession *session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        id key = [json isKindOfClass:NSDictionary.class] ? json[@"key"] : nil;
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        SGLog(@"taurus ai: the sign-in to OpenRouter: %ld", (long)status);
        // The page needs a moment to be gone before anything else can be shown.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            BOOL got = [key isKindOfClass:NSString.class] && [key length];
            [self finish:got ? key : nil problem:got ? nil : @"OpenRouter gave no key. Try again."];
        });
    }] resume];
    [session finishTasksAndInvalidate];
}

- (void)finish:(NSString *)key problem:(NSString *)problem {
    // The page's own end, after the code was already on its way.
    if (_over || (!key && !problem && !_verifier)) return;
    _over = YES;
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self stopListening];
    _page = nil;
    void (^done)(NSString *, NSString *) = _done;
    _done = nil;
    if (done) done(key, problem);
}

@end

void SGAIOpenRouterSignIn(void (^done)(NSString *key, NSString *problem)) {
    static SGAIOpenRouterLogin *login;   // kept while its page is open
    login = [SGAIOpenRouterLogin new];
    login.done = ^(NSString *key, NSString *problem) {
        done(key, problem);
        login = nil;
    };
    [login start];
}
