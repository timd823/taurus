import UIKit

final class StatusViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let summaryLabel = UILabel()
    private let updatedLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let percentLabel = UILabel()

    // percentLabel, progressView, summaryLabel, updatedLabel, divider
    private let fixedHeaderRowCount = 5

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Taurus Android"
        view.backgroundColor = .black
        overrideUserInterfaceStyle = .dark
        navigationController?.navigationBar.prefersLargeTitles = true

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

        summaryLabel.font = .systemFont(ofSize: 16, weight: .regular)
        summaryLabel.textColor = .lightGray
        summaryLabel.numberOfLines = 0

        updatedLabel.font = .systemFont(ofSize: 12, weight: .medium)
        updatedLabel.textColor = .gray

        let divider = UIView()
        divider.backgroundColor = .darkGray
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true

        stack.addArrangedSubview(percentLabel)
        stack.addArrangedSubview(progressView)
        stack.addArrangedSubview(summaryLabel)
        stack.addArrangedSubview(updatedLabel)
        stack.addArrangedSubview(divider)

        apply(StatusStore.loadBundled())
        StatusStore.fetchRemote { [weak self] remote in
            if let remote { self?.apply(remote) }
        }
    }

    @objc private func refreshPulled() {
        StatusStore.fetchRemote { [weak self] remote in
            self?.scrollView.refreshControl?.endRefreshing()
            if let remote { self?.apply(remote) }
        }
    }

    private func apply(_ status: AppStatus?) {
        guard let status else { return }
        percentLabel.text = "\(status.overallPercent)%"
        progressView.setProgress(Float(status.overallPercent) / 100, animated: true)
        summaryLabel.text = status.summary
        updatedLabel.text = "Last updated: \(status.updated)"

        stack.arrangedSubviews.dropFirst(fixedHeaderRowCount).forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for milestone in status.milestones {
            stack.addArrangedSubview(makeRow(for: milestone))
        }
    }

    private func makeRow(for milestone: StatusMilestone) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 10
        row.alignment = .top

        let icon = UIImageView(image: UIImage(systemName: milestone.done ? "checkmark.circle.fill" : "circle"))
        icon.tintColor = milestone.done ? .systemGreen : .systemGray
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2

        let title = UILabel()
        title.text = milestone.title
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.textColor = .white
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
}
