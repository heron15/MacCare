// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

extension DockerJunk {
    public var safety: CleanupSafety {
        switch self {
        case .buildCache: .safe
        case .image: .review
        }
    }

    public var detail: String {
        switch self {
        case .buildCache: "Saved steps from earlier “docker build” runs."
        case .image: "An image that no container uses."
        }
    }

    public var guide: CleanupGuide {
        switch self {
        case .buildCache:
            CleanupGuide(
                effect: "The next “docker build” of each project starts from zero and takes longer once.",
                restore: "No. Docker recreates it during the next build, so you need internet for downloads.",
                risk: .low, riskNote: "Running containers, images and databases are not touched."
            )
        case .image:
            CleanupGuide(
                effect: "You cannot start a container from this image until you have it again.",
                restore: "Yes, if you need it later: “docker pull” for a published image, or “docker build” for your own.",
                risk: .medium,
                riskNote: "An image you built and never pushed is gone for good unless you still have its Dockerfile and code."
            )
        }
    }
}
