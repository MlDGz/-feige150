import UIKit

/// 「支持作者」页。
///
/// 展示本分支作者（gcjer）的收款方式与说明，和上游的「赞赏与支持」（赞助者名单）分开。
/// 收款码图片放在 `App/Support/donate.png`（可选 `donate-alipay.png`），
/// 存在时直接显示；不存在时只显示说明文字，不会报错。
final class DonateViewController: UIViewController {

    private let scrollView = UIScrollView()
    private let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = CWL("支持作者")
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        stack.axis = .vertical
        stack.spacing = 18
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 20, leading: 20, bottom: 40, trailing: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scrollView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])

        build()
    }

    private func build() {
        stack.addArrangedSubview(card(title: CWL("关于这个分支"),
            body: CWL("""
            本分支在原项目基础上加入了本田系仪表（五羊本田 / 新大洲本田）的投屏适配，\
            包括尺寸自适应、触屏操作、日夜模式与稳定性修复，全部由我一个人在业余时间维护。

            如果它帮到了你，欢迎请我喝杯咖啡。不打赏也完全不影响使用，功能都是免费的。
            """)))

        // 微信
        if let wechat = loadImage(named: "donate") {
            stack.addArrangedSubview(qrCard(title: CWL("微信赞赏"), image: wechat))
        }
        // 支付宝
        if let alipay = loadImage(named: "donate-alipay") {
            stack.addArrangedSubview(qrCard(title: CWL("支付宝"), image: alipay))
        }
        if loadImage(named: "donate") == nil, loadImage(named: "donate-alipay") == nil {
            stack.addArrangedSubview(card(title: CWL("收款方式"),
                body: CWL("维护者尚未上传收款码。你可以通过下方「反馈与建议」联系作者获取。")))
        }

        // 非金钱支持
        stack.addArrangedSubview(card(title: CWL("也可以这样支持"),
            body: CWL("""
            · 把使用体验和适配结果告诉我（尤其是新车型）

            · 遇到问题时导出诊断日志（设置 → 日志 → 详细日志 → 导出）
                这样我能直接定位，比描述快很多

            · 向其他车友推荐本项目
            """)))

        let github = UIButton(type: .system)
        github.setTitle(CWL("在 GitHub 上关注 / 提 Issue"), for: .normal)
        github.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        github.addTarget(self, action: #selector(openGitHub), for: .touchUpInside)
        stack.addArrangedSubview(github)
    }

    private func card(title: String, body: String) -> UIView {
        let container = UIView()
        container.backgroundColor = .secondarySystemGroupedBackground
        container.layer.cornerRadius = 16
        container.layer.cornerCurve = .continuous

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.adjustsFontForContentSizeCategory = true

        let bodyLabel = UILabel()
        bodyLabel.text = body
        bodyLabel.font = .preferredFont(forTextStyle: .subheadline)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.numberOfLines = 0
        bodyLabel.adjustsFontForContentSizeCategory = true

        let stack = UIStackView(arrangedSubviews: [titleLabel, bodyLabel])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -18)
        ])
        return container
    }

    private func qrCard(title: String, image: UIImage) -> UIView {
        let container = UIView()
        container.backgroundColor = .secondarySystemGroupedBackground
        container.layer.cornerRadius = 16
        container.layer.cornerCurve = .continuous

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.textAlignment = .center
        titleLabel.adjustsFontForContentSizeCategory = true

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 12
        imageView.layer.cornerCurve = .continuous
        imageView.clipsToBounds = true
        imageView.widthAnchor.constraint(lessThanOrEqualToConstant: 240).isActive = true
        imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor).isActive = true

        let hint = UILabel()
        hint.text = CWL("长按图片可保存到相册")
        hint.font = .preferredFont(forTextStyle: .caption1)
        hint.textColor = .tertiaryLabel
        hint.textAlignment = .center
        hint.adjustsFontForContentSizeCategory = true

        let stack = UIStackView(arrangedSubviews: [titleLabel, imageView, hint])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -18)
        ])
        return container
    }

    private func loadImage(named name: String) -> UIImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let data = try? Data(contentsOf: url) {
            return UIImage(data: data)
        }
        return UIImage(named: name)
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/gcjer/CarWithin-wuyang") {
            UIApplication.shared.open(url)
        }
    }
}
