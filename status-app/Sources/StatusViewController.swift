import UIKit

final class StatusViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let summaryLabel = UILabel()
    private let updatedLabel = UILabel()
    private let fetchStatusLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let percentLabel = UILabel()
    private let countsLabel = UILabel()
    private let logHeader = UILabel()

    private let spinner = UIActivityIndicatorView(style: .medium)
    private lazy var refreshButton = UIBarButtonItem(
        image: UIImage(systemName: "arrow.clockwise"),
        style: .plain,
        target: self,
        action: #selector(refreshTapped)
    )

    // percentLabel, progressView, countsLabel, summaryLabel, updatedLabel, fetchStatusLabel, divider
    private let fixedHeaderRowCount = 7

    private var milestoneCount = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Taurus Android"
        view.backgroundColor = .black
        overrideUserInterfaceStyle = .dark
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationItem.rightBarButtonItem = refreshButton

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)
        scrollView.refreshControl = refresh

        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -40),
            stack.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -40),
        ])

        percentLabel.font = .systemFont(ofSize: 34, weight: .bold)
        percentLabel.textColor = .white

        progressView.progressTintColor = .systemGreen
        progressView.trackTintColor = .darkGray

        countsLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        countsLabel.textColor = .white
        countsLabel.numberOfLines = 0

        summaryLabel.font = .systemFont(ofSize: 16, weight: .regular)
        summaryLabel.textColor = .lightGray
        summaryLabel.numberOfLines = 0

        updatedLabel.font = .systemFont(ofSize: 12, weight: .medium)
        updatedLabel.textColor = .gray

        fetchStatusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        fetchStatusLabel.textColor = .systemGray
        fetchStatusLabel.numberOfLines = 0

        let divider = UIView()
        divider.backgroundColor = .darkGray
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true

        logHeader.text = "Verlauf"
        logHeader.font = .systemFont(ofSize: 13, weight: .bold)
        logHeader.textColor = .systemGray

        stack.addArrangedSubview(percentLabel)
        stack.addArrangedSubview(progressView)
        stack.addArrangedSubview(countsLabel)
        stack.addArrangedSubview(summaryLabel)
        stack.addArrangedSubview(updatedLabel)
        stack.addArrangedSubview(fetchStatusLabel)
        stack.addArrangedSubview(divider)

        apply(StatusStore.loadBundled())
        fetchStatusLabel.text = "Lade aktuelle Daten …"
        fetchLive()
    }

    @objc private func refreshTapped() { fetchLive() }

    @objc private func refreshPulled() {
        fetchLive { [weak self] in self?.scrollView.refreshControl?.endRefreshing() }
    }

    private func fetchLive(completion: (() -> Void)? = nil) {
        setLoading(true)
        StatusStore.fetchRemote { [weak self] status, result in
            self?.setLoading(false)
            switch result {
            case .live(let fetchedAt):
                self?.fetchStatusLabel.textColor = .systemGreen
                self?.fetchStatusLabel.text = "Live aktualisiert um \(Self.timeFormatter.string(from: fetchedAt))"
                if let status { self?.apply(status) }
            case .failed:
                self?.fetchStatusLabel.textColor = .systemOrange
                self?.fetchStatusLabel.text = "Konnte nicht live laden — zeige zwischengespeicherten Stand"
            case .bundled:
                break
            }
            completion?()
        }
    }

    private func setLoading(_ loading: Bool) {
        if loading {
            spinner.startAnimating()
            navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
            refreshButton.isEnabled = false
        } else {
            spinner.stopAnimating()
            navigationItem.rightBarButtonItem = refreshButton
            refreshButton.isEnabled = true
        }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private func apply(_ status: AppStatus?) {
        guard let status else { return }
        percentLabel.text = "\(status.overallPercent)%"
        progressView.setProgress(Float(status.overallPercent) / 100, animated: true)
        summaryLabel.text = status.summary
        updatedLabel.text = "Stand: \(status.updated)"

        stack.arrangedSubviews.dropFirst(fixedHeaderRowCount).forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let done = status.milestones.filter { $0.kind == .done }
        let todo = status.milestones.filter { $0.kind == .todo }
        let unavailable = status.milestones.filter { $0.kind == .unavailable }
        countsLabel.text = "\(done.count) fertig · \(todo.count) offen · \(unavailable.count) nicht auf Android"

        let groups: [(String, UIColor, [StatusMilestone])] = [
            ("Noch zu tun", .systemOrange, todo),
            ("Fertig", .systemGreen, done),
            ("Nicht auf Android möglich oder nicht geplant", .systemGray, unavailable),
        ]
        for (title, color, items) in groups where !items.isEmpty {
            stack.addArrangedSubview(makeSectionHeader("\(title) (\(items.count))", color: color))
            for milestone in items {
                stack.addArrangedSubview(makeMilestoneRow(milestone))
            }
        }
        milestoneCount = status.milestones.count

        if let log = status.log, !log.isEmpty {
            stack.addArrangedSubview(logHeader)
            for entry in log {
                stack.addArrangedSubview(makeLogRow(entry))
            }
        }
    }

    private func makeSectionHeader(_ text: String, color: UIColor) -> UIView {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = .systemFont(ofSize: 13, weight: .bold)
        label.textColor = color
        label.numberOfLines = 0
        let wrapper = UIStackView(arrangedSubviews: [label])
        wrapper.axis = .vertical
        wrapper.isLayoutMarginsRelativeArrangement = true
        wrapper.layoutMargins = UIEdgeInsets(top: 12, left: 0, bottom: 0, right: 0)
        return wrapper
    }

    private func makeMilestoneRow(_ milestone: StatusMilestone) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 10
        row.alignment = .top

        let symbol: String
        let tint: UIColor
        switch milestone.kind {
        case .done:
            symbol = "checkmark.circle.fill"
            tint = .systemGreen
        case .todo:
            symbol = "circle"
            tint = .systemOrange
        case .unavailable:
            symbol = "minus.circle"
            tint = .systemGray
        }
        let icon = UIImageView(image: UIImage(systemName: symbol))
        icon.tintColor = tint
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2

        if let area = milestone.area, !area.isEmpty {
            let areaLabel = UILabel()
            areaLabel.text = area.uppercased()
            areaLabel.font = .systemFont(ofSize: 11, weight: .semibold)
            areaLabel.textColor = .systemGray
            labels.addArrangedSubview(areaLabel)
        }

        let title = UILabel()
        title.text = milestone.title
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.textColor = milestone.kind == .unavailable ? .lightGray : .white
        title.numberOfLines = 0
        labels.addArrangedSubview(title)

        if let note = milestone.note, !note.isEmpty {
            let noteLabel = UILabel()
            noteLabel.text = note
            noteLabel.font = .systemFont(ofSize: 13, weight: .regular)
            noteLabel.textColor = .gray
            noteLabel.numberOfLines = 0
            labels.addArrangedSubview(noteLabel)
        }

        row.addArrangedSubview(icon)
        row.addArrangedSubview(labels)
        return row
    }

    private func makeLogRow(_ entry: StatusLogEntry) -> UIView {
        let row = UIStackView()
        row.axis = .vertical
        row.spacing = 2

        let dateLabel = UILabel()
        dateLabel.text = entry.date
        dateLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        dateLabel.textColor = .systemGray

        let textLabel = UILabel()
        textLabel.text = entry.text
        textLabel.font = .systemFont(ofSize: 14, weight: .regular)
        textLabel.textColor = .lightGray
        textLabel.numberOfLines = 0

        row.addArrangedSubview(dateLabel)
        row.addArrangedSubview(textLabel)
        return row
    }
}
