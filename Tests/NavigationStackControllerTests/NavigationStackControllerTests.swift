#if os(macOS)
import AppKit
import Testing
@testable import NavigationStackController

@MainActor
@Test func initializesWithRootViewController() {
    let rootViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    #expect(navigationController.viewControllers.count == 1)
    #expect(navigationController.topViewController === rootViewController)
    #expect(navigationController.canGoBack == false)
    #expect(navigationController.canGoForward == false)
}

@MainActor
@Test func pushClearsForwardHistory() {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let secondViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.pushViewController(firstViewController, animated: false)
    let poppedViewController = navigationController.popViewController(animated: false)
    navigationController.pushViewController(secondViewController, animated: false)

    #expect(poppedViewController === firstViewController)
    #expect(navigationController.viewControllers.map(ObjectIdentifier.init) == [rootViewController, secondViewController].map(ObjectIdentifier.init))
    #expect(navigationController.forwardViewControllers.isEmpty)
    #expect(navigationController.children.contains { $0 === rootViewController })
    #expect(navigationController.children.contains { $0 === secondViewController })
    #expect(!navigationController.children.contains { $0 === firstViewController })
}

@MainActor
@Test func pushRejectsDuplicateViewControllerInstances() {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let secondViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.pushViewController(firstViewController, animated: false)
    navigationController.pushViewController(firstViewController, animated: false)

    #expect(identifiers(navigationController.viewControllers) == identifiers([rootViewController, firstViewController]))

    navigationController.pushViewController(secondViewController, animated: false)
    navigationController.goBack(animated: false)
    navigationController.pushViewController(secondViewController, animated: false)

    #expect(identifiers(navigationController.viewControllers) == identifiers([rootViewController, firstViewController]))
    #expect(identifiers(navigationController.forwardViewControllers) == identifiers([secondViewController]))
}

@MainActor
@Test func setViewControllersRejectsDuplicateViewControllerInstances() {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.setViewControllers([rootViewController, firstViewController, firstViewController], animated: false)

    #expect(identifiers(navigationController.viewControllers) == identifiers([rootViewController]))
    #expect(NavigationStackController.hasUniqueViewControllerInstances([rootViewController, firstViewController]))
    #expect(!NavigationStackController.hasUniqueViewControllerInstances([rootViewController, firstViewController, firstViewController]))
}

@MainActor
@Test func willShowReentrantNavigationIsIgnored() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let reentrantViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)
    let delegate = ReentrantNavigationDelegate()

    _ = navigationController.view
    delegate.onWillShow = { controller in
        controller.pushViewController(reentrantViewController, animated: false)
    }
    navigationController.delegate = delegate

    navigationController.pushViewController(pushedViewController, animated: false)

    #expect(navigationController.topViewController === pushedViewController)
    #expect(identifiers(navigationController.viewControllers) == identifiers([rootViewController, pushedViewController]))
    #expect(!navigationController.children.contains { $0 === reentrantViewController })
}

@MainActor
@Test func backAndForwardMoveViewControllersBetweenStacks() {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let secondViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.pushViewController(firstViewController, animated: false)
    navigationController.pushViewController(secondViewController, animated: false)

    let poppedViewController = navigationController.goBack(animated: false)
    #expect(poppedViewController === secondViewController)
    #expect(navigationController.topViewController === firstViewController)
    #expect(navigationController.forwardViewControllers.last === secondViewController)

    let restoredViewController = navigationController.goForward(animated: false)
    #expect(restoredViewController === secondViewController)
    #expect(navigationController.topViewController === secondViewController)
    #expect(navigationController.forwardViewControllers.isEmpty)
}

@MainActor
@Test func animatedBackUpdatesHistoryBeforeWillShow() {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let secondViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)
    let delegate = ReentrantNavigationDelegate()
    var observedTopViewController: NSViewController?
    var observedCanGoForward = false
    var observedForwardViewController: NSViewController?

    navigationController.transitionDuration = 0
    navigationController.pushViewController(firstViewController, animated: false)
    navigationController.pushViewController(secondViewController, animated: false)
    _ = navigationController.view
    delegate.onWillShow = { controller in
        observedTopViewController = controller.topViewController
        observedCanGoForward = controller.canGoForward
        observedForwardViewController = controller.forwardViewControllers.first
    }
    navigationController.delegate = delegate

    #expect(navigationController.goBack(animated: true) === secondViewController)
    #expect(observedTopViewController === firstViewController)
    #expect(observedCanGoForward)
    #expect(observedForwardViewController === secondViewController)
    #expect(navigationController.topViewController === firstViewController)
}

@MainActor
@Test func animatedBackKeepsOutgoingVisibleUntilAnimationCompletes() async throws {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let secondViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.transitionDuration = 0.05
    navigationController.pushViewController(firstViewController, animated: false)
    navigationController.pushViewController(secondViewController, animated: false)

    #expect(navigationController.goBack(animated: true) === secondViewController)
    #expect(navigationController.topViewController === firstViewController)
    #expect(navigationController.visibleViewController === secondViewController)

    try await waitForTopViewControllerToBecomeVisible(navigationController)

    #expect(navigationController.topViewController === firstViewController)
    #expect(navigationController.visibleViewController === firstViewController)
}

@MainActor
@Test func animatedPushKeepsOutgoingVisibleUntilAnimationCompletes() async throws {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.transitionDuration = 0.05

    navigationController.pushViewController(pushedViewController, animated: true)
    navigationController.view.layoutSubtreeIfNeeded()

    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.visibleViewController === rootViewController)

    try await waitForTopViewControllerToBecomeVisible(navigationController)

    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.visibleViewController === pushedViewController)
}

@MainActor
@Test func animatedForwardUpdatesHistoryBeforeWillShow() {
    let rootViewController = TestViewController()
    let firstViewController = TestViewController()
    let secondViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)
    let delegate = ReentrantNavigationDelegate()
    var observedTopViewController: NSViewController?
    var observedCanGoForward = true

    navigationController.transitionDuration = 0
    navigationController.pushViewController(firstViewController, animated: false)
    navigationController.pushViewController(secondViewController, animated: false)
    _ = navigationController.view
    navigationController.goBack(animated: false)
    delegate.onWillShow = { controller in
        observedTopViewController = controller.topViewController
        observedCanGoForward = controller.canGoForward
    }
    navigationController.delegate = delegate

    #expect(navigationController.goForward(animated: true) === secondViewController)
    #expect(observedTopViewController === secondViewController)
    #expect(!observedCanGoForward)
    #expect(navigationController.topViewController === secondViewController)
}

@MainActor
@Test func loadingViewInstallsTopViewController() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.pushViewController(pushedViewController, animated: false)
    _ = navigationController.view

    #expect(navigationController.view.subviews.contains { $0 === pushedViewController.view })
    #expect(!navigationController.view.subviews.contains { $0 === rootViewController.view })
}

@MainActor
@Test func repeatedBackForwardKeepsAdjacentHistoryOrder() {
    let viewControllers = (1...6).map { _ in TestViewController() }
    let navigationController = NavigationStackController(rootViewController: viewControllers[0])

    for viewController in viewControllers.dropFirst() {
        navigationController.pushViewController(viewController, animated: false)
    }

    for _ in 0..<5 {
        #expect(navigationController.topViewController === viewControllers[5])
        #expect(navigationController.goBack(animated: false) === viewControllers[5])
        #expect(navigationController.topViewController === viewControllers[4])
        #expect(navigationController.goForward(animated: false) === viewControllers[5])
    }

    #expect(navigationController.goBack(animated: false) === viewControllers[5])
    #expect(navigationController.goBack(animated: false) === viewControllers[4])
    #expect(navigationController.goBack(animated: false) === viewControllers[3])
    #expect(navigationController.topViewController === viewControllers[2])
    #expect(navigationController.goForward(animated: false) === viewControllers[3])
    #expect(navigationController.topViewController === viewControllers[3])
}

@MainActor
@Test func multipleBacksExposeForwardHistoryInNavigationOrder() {
    let viewControllers = (1...4).map { _ in TestViewController() }
    let navigationController = NavigationStackController(rootViewController: viewControllers[0])

    for viewController in viewControllers.dropFirst() {
        navigationController.pushViewController(viewController, animated: false)
    }

    #expect(navigationController.goBack(animated: false) === viewControllers[3])
    #expect(navigationController.goBack(animated: false) === viewControllers[2])
    #expect(identifiers(navigationController.forwardViewControllers) == identifiers([viewControllers[2], viewControllers[3]]))
    #expect(navigationController.goForward(animated: false) === viewControllers[2])
}

@MainActor
@Test func popToRootMovesPoppedControllersIntoForwardHistoryInNavigationOrder() {
    let viewControllers = (1...4).map { _ in TestViewController() }
    let navigationController = NavigationStackController(rootViewController: viewControllers[0])

    for viewController in viewControllers.dropFirst() {
        navigationController.pushViewController(viewController, animated: false)
    }

    let poppedViewControllers = navigationController.popToRootViewController(animated: false)

    #expect(identifiers(poppedViewControllers) == identifiers(Array(viewControllers[1...3])))
    #expect(identifiers(navigationController.forwardViewControllers) == identifiers(Array(viewControllers[1...3])))
    #expect(navigationController.goForward(animated: false) === viewControllers[1])
}

@MainActor
@Test func setViewControllersClearsForwardHistoryAndReconcilesChildren() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let replacementRootViewController = TestViewController()
    let replacementTopViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.pushViewController(pushedViewController, animated: false)
    navigationController.goBack(animated: false)
    navigationController.setViewControllers([replacementRootViewController, replacementTopViewController], animated: false)

    #expect(navigationController.forwardViewControllers.isEmpty)
    #expect(navigationController.topViewController === replacementTopViewController)
    #expect(identifiers(navigationController.children) == identifiers([replacementRootViewController, replacementTopViewController]))
}

@MainActor
@Test func clearingForwardHistoryKeepsTheVisibleEditorFocused() throws {
    _ = NSApplication.shared
    let root = TestViewController()
    let navigation = NavigationStackController(rootViewController: root)
    let window = NSWindow(contentRect: root.view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentViewController = navigation
    defer { window.contentViewController = nil }
    navigation.pushViewController(TestViewController(), animated: false)
    navigation.goBack(animated: false)
    let editor = NSTextView(frame: root.view.bounds)
    root.view.addSubview(editor)
    try #require(window.makeFirstResponder(editor))
    try #require(window.firstResponder === editor)

    navigation.setViewControllers([root], animated: false)

    #expect(navigation.forwardViewControllers.isEmpty)
    #expect(window.firstResponder === editor)
}

@MainActor
@Test func animatedSetViewControllersKeepsOutgoingControllerContainedDuringWillShow() {
    let rootViewController = TestViewController()
    let outgoingViewController = TestViewController()
    let replacementRootViewController = TestViewController()
    let replacementTopViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)
    let delegate = ReentrantNavigationDelegate()
    var observedChildren: [NSViewController] = []

    navigationController.transitionDuration = 0
    navigationController.pushViewController(outgoingViewController, animated: false)
    _ = navigationController.view
    delegate.onWillShow = { controller in
        observedChildren = controller.children
    }
    navigationController.delegate = delegate

    navigationController.setViewControllers([replacementRootViewController, replacementTopViewController], animated: true)

    #expect(observedChildren.contains { $0 === outgoingViewController })
    #expect(observedChildren.contains { $0 === replacementRootViewController })
    #expect(observedChildren.contains { $0 === replacementTopViewController })
}

@MainActor
@Test func rightToLeftBackTransitionReversesFrameOffsets() {
    let fromViewController = TestViewController()
    let toViewController = TestViewController()
    let transition = NavigationStackController.Transition(
        from: fromViewController,
        to: toViewController,
        direction: .back,
        operation: .back
    )

    transition.apply(
        progress: 0.25,
        in: NSRect(x: 0, y: 0, width: 200, height: 100),
        parallaxFactor: 0.25,
        layoutDirection: .rightToLeft,
        animated: false
    )

    #expect(isApproximatelyEqual(fromViewController.view.frame.origin.x, -50))
    #expect(isApproximatelyEqual(toViewController.view.frame.origin.x, 37.5))
}

@MainActor
@Test func backTransitionDoesNotExposeContainerBackgroundNearCompletion() {
    let fromViewController = TestViewController()
    let toViewController = TestViewController()
    let transition = NavigationStackController.Transition(
        from: fromViewController,
        to: toViewController,
        direction: .back,
        operation: .back
    )

    transition.apply(
        progress: 0.95,
        in: NSRect(x: 0, y: 0, width: 200, height: 100),
        parallaxFactor: 0.25,
        layoutDirection: .leftToRight,
        animated: false
    )

    #expect(toViewController.view.frame.maxX >= fromViewController.view.frame.minX)
}

@MainActor
@Test func backTransitionInstallsBackdropBehindParallaxedIncomingView() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
    navigationController.pushViewController(pushedViewController, animated: false)

    #expect(navigationController.beginSwipeGesture(direction: .back))
    defer {
        navigationController.endSwipeGesture(committed: false, duration: 0) { }
    }

    let subviews = navigationController.view.subviews
    #expect(subviews.count == 3)
    #expect(subviews[0] is NavigationTransitionBackdropView)
    let incomingTransitionView = subviews[1] as? NavigationTransitionContentView
    let outgoingTransitionView = subviews[2] as? NavigationTransitionContentView
    #expect(incomingTransitionView?.contentView === rootViewController.view)
    #expect(outgoingTransitionView?.contentView === pushedViewController.view)
    #expect(incomingTransitionView?.layer?.masksToBounds == true)
    #expect(outgoingTransitionView?.layer?.masksToBounds == true)
    #expect(isApproximatelyEqual(incomingTransitionView?.frame.origin.x ?? 0, -navigationController.parallaxFactor * 200))
    #expect(isApproximatelyEqual(rootViewController.view.frame.origin.x, 0))
}

@MainActor
@Test func backTransitionAnimatesHorizontalScrollViewThroughTransitionHost() {
    let rootViewController = HorizontalScrollRootViewController()
    let pushedViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
    navigationController.pushViewController(pushedViewController, animated: false)

    #expect(navigationController.beginSwipeGesture(direction: .back))
    defer {
        navigationController.endSwipeGesture(committed: false, duration: 0) { }
    }

    navigationController.handleSwipeGesture(progress: 0.5)

    let subviews = navigationController.view.subviews
    #expect(subviews.count == 3)
    let incomingTransitionView = subviews[1] as? NavigationTransitionContentView
    let outgoingTransitionView = subviews[2] as? NavigationTransitionContentView
    #expect(incomingTransitionView?.contentView === rootViewController.view)
    #expect(outgoingTransitionView?.contentView === pushedViewController.view)
    #expect(rootViewController.view is NSScrollView)
    #expect(pushedViewController.view is NSScrollView)
    #expect(incomingTransitionView?.layer?.masksToBounds == true)
    #expect(outgoingTransitionView?.layer?.masksToBounds == true)
    #expect(isApproximatelyEqual(incomingTransitionView?.frame.origin.x ?? 0, -navigationController.parallaxFactor * 100))
    #expect(isApproximatelyEqual(outgoingTransitionView?.frame.origin.x ?? 0, 100))
    #expect(isApproximatelyEqual(rootViewController.view.frame.origin.x, 0))
    #expect(isApproximatelyEqual(pushedViewController.view.frame.origin.x, 0))
}

@Test func swipeStartClassifierRequiresHorizontalThresholdAndHysteresis() {
    let classifier = NavigationSwipeStartClassifier(minimumHorizontalDistance: 10, verticalHysteresis: 1.2)

    #expect(classifier.decision(deltaX: 4, deltaY: 2) == .pending)
    #expect(classifier.decision(deltaX: 9, deltaY: 0) == .pending)
    #expect(classifier.decision(deltaX: 12, deltaY: 11) == .pending)
    #expect(classifier.decision(deltaX: 12, deltaY: 4) == .start)
    #expect(classifier.decision(deltaX: 4, deltaY: 12) == .cancel)
}

@MainActor
@Test func swipeDirectionFollowsLayoutDirection() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)
    let viewGestureController = NavigationViewGestureController(navigationController: navigationController)

    _ = navigationController.view
    navigationController.pushViewController(pushedViewController, animated: false)

    #expect(isBack(viewGestureController.navigationDirection(forSwipeGestureAmount: 0.1)))
    #expect(isForward(viewGestureController.navigationDirection(forSwipeGestureAmount: -0.1)))
}

@MainActor
@Test func horizontalScrollConflictResolverDefersOnlyWhenScrollViewCanMoveInSwipeDirection() {
    let scrollView = makeHorizontalTestScrollView(visibleWidth: 100, documentWidth: 300)

    #expect(!NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: 20))
    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: -20))

    scrollView.contentView.scroll(to: NSPoint(x: 100, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: 20))
    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: -20))

    scrollView.contentView.scroll(to: NSPoint(x: 200, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: 20))
    #expect(!NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: -20))
}

@MainActor
@Test(arguments: [CGFloat(1), 5, 20])
func horizontalScrollConflictResolverFindsScrollableViewAtEventLocation(deltaX: CGFloat) {
    let containerView = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
    let scrollView = makeHorizontalTestScrollView(visibleWidth: 100, documentWidth: 300)
    scrollView.frame.origin = NSPoint(x: 20, y: 10)
    containerView.addSubview(scrollView)

    let hitView = containerView.hitTest(NSPoint(x: 50, y: 40))

    #expect(!NavigationHorizontalScrollConflictResolver.canScrollHorizontally(from: hitView, inside: containerView, deltaX: deltaX))
    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(from: hitView, inside: containerView, deltaX: -deltaX))
}

@MainActor
@Test func horizontalScrollConflictResolverDefersZeroDeltaOverScrollableView() {
    let containerView = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
    let scrollView = makeHorizontalTestScrollView(visibleWidth: 100, documentWidth: 300)
    containerView.addSubview(scrollView)

    let hitView = containerView.hitTest(NSPoint(x: 50, y: 40))

    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(from: hitView, inside: containerView, deltaX: 0))

    scrollView.contentView.scroll(to: NSPoint(x: 200, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(from: hitView, inside: containerView, deltaX: 0))
}

@MainActor
@Test(arguments: [NSPoint.zero, NSPoint(x: 300, y: 20)])
func embeddedNavigationResolvesScrollConflictAtWindowEventLocation(origin: NSPoint) {
    _ = NSApplication.shared
    let host = TestViewController()
    host.view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
    let scrollRootViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: scrollRootViewController)
    host.addChild(navigationController)
    host.view.addSubview(navigationController.view)
    navigationController.view.frame = NSRect(origin: origin, size: NSSize(width: 300, height: 180))

    let window = NSWindow(contentRect: host.view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentViewController = host
    defer { window.contentViewController = nil }
    host.view.layoutSubtreeIfNeeded()

    let scrollView = scrollRootViewController.view as! NSScrollView
    scrollView.documentView?.frame.size.width = 600
    scrollView.layoutSubtreeIfNeeded()
    let location = scrollView.convert(NSPoint(x: 50, y: 40), to: nil)

    #expect(navigationController.shouldDeferSwipeTrackingToHorizontalScrollView(
        at: location, horizontalDelta: -5
    ))
    #expect(!navigationController.shouldDeferSwipeTrackingToHorizontalScrollView(
        at: location, horizontalDelta: 5
    ))
}

@MainActor
@Test func rootScrollViewCanForwardSwipeTrackingThroughNavigationControllerResponder() {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.pushViewController(scrollRootViewController, animated: false)

    #expect(navigationController.wantsScrollEventsForSwipeTracking(on: .horizontal))
    #expect(navigationController.wantsForwardedScrollEvents(for: .horizontal))
    #expect(!navigationController.wantsScrollEventsForSwipeTracking(on: .vertical))
    #expect(!navigationController.wantsForwardedScrollEvents(for: .vertical))

    let trackingResponder = firstSwipeTrackingResponder(startingAt: scrollRootViewController.view, axis: .horizontal)
    let isNavigationTrackingResponder = trackingResponder === navigationController.view || trackingResponder === navigationController
    #expect(isNavigationTrackingResponder)
}

@MainActor
@Test func enclosingScrollViewCanAskNavigationContainerToHandleSwipeThroughLibrarySelector() {
    let rootViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)
    let enclosingScrollView = makeHorizontalTestScrollView(visibleWidth: 100, documentWidth: 300)
    let handleSwipeSelector = #selector(NavigationStackController.handleForwardedSwipe(with:ignoringHorizontalScrollViews:))

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    enclosingScrollView.documentView = navigationController.view

    #expect(navigationController.view.enclosingScrollView === enclosingScrollView)
    #expect(navigationController.view.responds(to: handleSwipeSelector))
    #expect(navigationController.responds(to: handleSwipeSelector))
}

@MainActor
@Test func pendingSwipeConsumesSmallBeganEventAtHorizontalEdge() {
    let rootViewController = TestViewController()
    let pushedViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.pushViewController(pushedViewController, animated: false)
    let scrollView = pushedViewController.view as! NSScrollView
    scrollView.documentView?.frame.size.width = 600
    scrollView.layoutSubtreeIfNeeded()

    let didHandle = navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 1, phase: .began, location: NSPoint(x: 50, y: 40)),
        ignoringHorizontalScrollViews: false
    )

    #expect(didHandle)
    #expect(navigationController.isGestureEventMonitorInstalled)
    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.visibleViewController === pushedViewController)

    #expect(!navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 0, phase: .ended, location: NSPoint(x: 50, y: 40)),
        requiringMatchingWindow: false
    ))
    #expect(!navigationController.isGestureEventMonitorInstalled)
}

@MainActor
@Test func librarySwipeSelectorCanCommitBackNavigationAfterSmallBeganEvent() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(pushedViewController, animated: false)

    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 1, phase: .began),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 220, phase: .changed),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 0, momentumPhase: .began),
        ignoringHorizontalScrollViews: false
    ))

    RunLoop.current.run(until: Date().addingTimeInterval(0.01))

    #expect(navigationController.topViewController === rootViewController)
    #expect(navigationController.forwardViewControllers.last === pushedViewController)
}

@MainActor
@Test func pendingSwipeLocalMonitorCapturesNestedScrollViewContinuation() {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(scrollRootViewController, animated: false)

    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 1, phase: .began),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.isGestureEventMonitorInstalled)

    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 220, phase: .changed),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.topViewController === scrollRootViewController)

    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 0, momentumPhase: .began),
        requiringMatchingWindow: false
    ))
    RunLoop.current.run(until: Date().addingTimeInterval(0.01))

    #expect(navigationController.topViewController === rootViewController)
    #expect(navigationController.forwardViewControllers.last === scrollRootViewController)
    #expect(!navigationController.isGestureEventMonitorInstalled)
}

@MainActor
@Test func zeroDeltaBeginningOverScrollableDescendantDoesNotCapturePendingSwipe() {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(scrollRootViewController, animated: false)

    let scrollView = scrollRootViewController.view as! NSScrollView
    scrollView.documentView?.frame.size.width = 600
    scrollView.layoutSubtreeIfNeeded()
    scrollView.contentView.scroll(to: NSPoint(x: 100, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(!navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 0, phase: .began, location: NSPoint(x: 50, y: 40)),
        ignoringHorizontalScrollViews: false
    ))
    #expect(!navigationController.isGestureEventMonitorInstalled)

    #expect(!navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 20, phase: .changed, location: NSPoint(x: 50, y: 40)),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.topViewController === scrollRootViewController)
    #expect(navigationController.forwardViewControllers.isEmpty)
}

@MainActor
@Test(arguments: [Int32(1), -1])
func smallOutwardSwipeAtScrollEdgeCanNavigate(horizontalSign: Int32) {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(scrollRootViewController, animated: false)
    navigationController.pushViewController(nextViewController, animated: false)
    navigationController.goBack(animated: false)

    let scrollView = scrollRootViewController.view as! NSScrollView
    scrollView.documentView?.frame.size.width = 600
    scrollView.layoutSubtreeIfNeeded()
    let origin = NSPoint(x: horizontalSign > 0 ? 0 : 300, y: 0)
    scrollView.contentView.scroll(to: origin)
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 5 * horizontalSign, phase: .began, location: NSPoint(x: 50, y: 40)),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.isGestureEventMonitorInstalled)
    #expect(navigationController.visibleViewController === scrollRootViewController)

    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: -horizontalSign, phase: .changed, location: NSPoint(x: 50, y: 40)),
        requiringMatchingWindow: false
    ))

    for _ in 0..<3 {
        #expect(navigationController.handleLocalGestureMonitorEvent(
            makeScrollWheelEvent(deltaX: 4 * horizontalSign, phase: .changed, location: NSPoint(x: 50, y: 40)),
            requiringMatchingWindow: false
        ))
    }
    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 220 * horizontalSign, phase: .changed, location: NSPoint(x: 50, y: 40)),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 0, phase: .ended, location: NSPoint(x: 50, y: 40)),
        requiringMatchingWindow: false
    ))

    #expect(navigationController.topViewController === (horizontalSign > 0 ? rootViewController : nextViewController))
    #expect(scrollView.contentView.bounds.origin == origin)
    #expect(!navigationController.isGestureEventMonitorInstalled)
}

@MainActor
@Test(arguments: [Int32(1), -1])
func pendingSwipeReturnsReversedInputToScrollableContent(horizontalSign: Int32) {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.pushViewController(scrollRootViewController, animated: false)
    navigationController.pushViewController(nextViewController, animated: false)
    navigationController.goBack(animated: false)

    let scrollView = scrollRootViewController.view as! NSScrollView
    scrollView.documentView?.frame.size.width = 600
    scrollView.layoutSubtreeIfNeeded()
    scrollView.contentView.scroll(to: NSPoint(x: horizontalSign > 0 ? 0 : 300, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: horizontalSign, phase: .began, location: NSPoint(x: 50, y: 40)),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.isGestureEventMonitorInstalled)

    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 0, phase: .changed, location: NSPoint(x: 50, y: 40)),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.isGestureEventMonitorInstalled)

    #expect(!navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: -20 * horizontalSign, phase: .changed, location: NSPoint(x: 50, y: 40)),
        requiringMatchingWindow: false
    ))
    #expect(!navigationController.isGestureEventMonitorInstalled)
    #expect(navigationController.topViewController === scrollRootViewController)
    #expect(navigationController.visibleViewController === scrollRootViewController)
    #expect(navigationController.forwardViewControllers.first === nextViewController)
}

@MainActor
@Test func touchEndFinishesSwipeWhenScrollWheelTerminalEventIsMissing() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(pushedViewController, animated: false)

    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 1, phase: .began),
        ignoringHorizontalScrollViews: false
    ))
    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 118, phase: .changed),
        ignoringHorizontalScrollViews: false
    ))

    #expect(navigationController.finishActiveSwipeGesture(cancelled: false))

    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.forwardViewControllers.isEmpty)

    navigationController.pushViewController(nextViewController, animated: false)
    #expect(navigationController.topViewController === nextViewController)
}

@MainActor
@Test(arguments: [NSEvent.Phase.began, .mayBegin])
func pendingForwardedSwipePreservesInitialScrollPolicy(initialPhase: NSEvent.Phase) throws {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(scrollRootViewController, animated: false)

    let scrollView = scrollRootViewController.view as! NSScrollView
    scrollView.documentView?.frame.size.width = 600
    scrollView.layoutSubtreeIfNeeded()
    scrollView.contentView.scroll(to: NSPoint(x: 100, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)
    let location = NSPoint(x: 50, y: 40)

    try #require(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: initialPhase == .mayBegin ? 0 : 5, phase: initialPhase, location: location),
        ignoringHorizontalScrollViews: true
    ))
    #expect(navigationController.isGestureEventMonitorInstalled)

    if initialPhase == .mayBegin {
        try #require(navigationController.handleLocalGestureMonitorEvent(
            makeScrollWheelEvent(deltaX: 5, phase: .began, location: location),
            requiringMatchingWindow: false
        ))
    }

    try #require(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 4, phase: .changed, location: location),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.isGestureEventMonitorInstalled)
    #expect(navigationController.topViewController === scrollRootViewController)

    try #require(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 220, phase: .changed, location: location),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 0, phase: .ended, location: location),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.topViewController === rootViewController)
    #expect(!navigationController.isGestureEventMonitorInstalled)
    #expect(scrollView.contentView.bounds.origin.x == 100)

    navigationController.goForward(animated: false)
    #expect(!navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 5, phase: .began, location: location),
        ignoringHorizontalScrollViews: false
    ))
    #expect(!navigationController.isGestureEventMonitorInstalled)
    #expect(navigationController.topViewController === scrollRootViewController)
}

@MainActor
@Test func activeSwipeLocalMonitorConsumesScrollWheelFromNestedHorizontalScrollView() {
    let rootViewController = TestViewController()
    let scrollRootViewController = HorizontalScrollRootViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(scrollRootViewController, animated: false)

    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 1, phase: .began),
        ignoringHorizontalScrollViews: true
    ))
    #expect(navigationController.handleForwardedSwipe(
        with: makeScrollWheelEvent(deltaX: 118, phase: .changed),
        ignoringHorizontalScrollViews: true
    ))

    let scrollView = scrollRootViewController.view as! NSScrollView
    scrollView.contentView.scroll(to: NSPoint(x: 100, y: 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)

    #expect(NavigationHorizontalScrollConflictResolver.canScrollHorizontally(scrollView, deltaX: 20))
    #expect(navigationController.handleLocalGestureMonitorEvent(
        makeScrollWheelEvent(deltaX: 20, phase: .changed),
        requiringMatchingWindow: false
    ))
    #expect(navigationController.topViewController === scrollRootViewController)
    #expect(navigationController.visibleViewController === scrollRootViewController)

    #expect(navigationController.finishActiveSwipeGesture(cancelled: true))
    #expect(navigationController.topViewController === scrollRootViewController)
}

@MainActor
@Test func changedPhaseSwipeCanStartAndMomentumCanFinishBackNavigation() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(pushedViewController, animated: false)

    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 220, phase: .changed))
    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 60, momentumPhase: .began))
    RunLoop.current.run(until: Date().addingTimeInterval(0.01))

    #expect(navigationController.topViewController === rootViewController)
    #expect(navigationController.forwardViewControllers.last === pushedViewController)

    navigationController.pushViewController(nextViewController, animated: false)
    #expect(navigationController.topViewController === nextViewController)
}

@MainActor
@Test func cancelledChangedPhaseSwipeRestoresCurrentPageAndAllowsPush() {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(pushedViewController, animated: false)

    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 120, phase: .changed))
    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 0, phase: .cancelled))

    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.forwardViewControllers.isEmpty)

    navigationController.pushViewController(nextViewController, animated: false)
    #expect(navigationController.topViewController === nextViewController)
}

@MainActor
@Test func changedPhaseSwipeWaitsForTerminalEventBeforeCancellingAndAllowsPush() async throws {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(pushedViewController, animated: false)

    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 120, phase: .changed))
    try await Task.sleep(nanoseconds: 350_000_000)

    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.forwardViewControllers.isEmpty)

    navigationController.pushViewController(nextViewController, animated: false)
    #expect(navigationController.topViewController === pushedViewController)

    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 0, phase: .cancelled))

    navigationController.pushViewController(nextViewController, animated: false)
    #expect(navigationController.topViewController === nextViewController)
}

@MainActor
@Test func changedPhaseSwipeWaitsForMomentumBeforeCompletingAndAllowsPush() async throws {
    let rootViewController = TestViewController()
    let pushedViewController = TestViewController()
    let nextViewController = TestViewController()
    let navigationController = NavigationStackController(rootViewController: rootViewController)

    _ = navigationController.view
    navigationController.view.frame = NSRect(x: 0, y: 0, width: 300, height: 80)
    navigationController.minimumSwipeAnimationDuration = 0
    navigationController.maximumSwipeAnimationDuration = 0
    navigationController.pushViewController(pushedViewController, animated: false)

    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 220, phase: .changed))
    try await Task.sleep(nanoseconds: 350_000_000)

    #expect(navigationController.topViewController === pushedViewController)
    #expect(navigationController.forwardViewControllers.isEmpty)

    navigationController.view.scrollWheel(with: makeScrollWheelEvent(deltaX: 60, momentumPhase: .began))

    #expect(navigationController.topViewController === rootViewController)
    #expect(navigationController.forwardViewControllers.last === pushedViewController)

    navigationController.pushViewController(nextViewController, animated: false)
    #expect(navigationController.topViewController === nextViewController)
}

private final class TestViewController: NSViewController {
    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
    }
}

private final class HorizontalScrollRootViewController: NSViewController {
    override func loadView() {
        view = makeHorizontalTestScrollView(visibleWidth: 100, documentWidth: 300)
    }
}

private final class ReentrantNavigationDelegate: NavigationStackControllerDelegate {
    var onWillShow: ((NavigationStackController) -> Void)?

    func navigationStackController(_ controller: NavigationStackController, willShow viewController: NSViewController, operation: NavigationStackOperation, animated: Bool) {
        onWillShow?(controller)
    }
}

@MainActor
private func waitForTopViewControllerToBecomeVisible(_ controller: NavigationStackController) async throws {
    let deadline = ContinuousClock.now + .seconds(3)
    while controller.visibleViewController !== controller.topViewController, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
}

private func identifiers(_ viewControllers: [NSViewController]) -> [ObjectIdentifier] {
    viewControllers.map(ObjectIdentifier.init)
}

@MainActor
private func firstSwipeTrackingResponder(startingAt responder: NSResponder, axis: NSEvent.GestureAxis) -> NSResponder? {
    var currentResponder: NSResponder? = responder

    while let responder = currentResponder {
        if responder.wantsScrollEventsForSwipeTracking(on: axis) {
            return responder
        }

        currentResponder = unsafe responder.nextResponder
    }

    return nil
}

@MainActor
private func makeHorizontalTestScrollView(visibleWidth: CGFloat, documentWidth: CGFloat) -> NSScrollView {
    let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: visibleWidth, height: 80))
    scrollView.hasHorizontalScroller = true
    scrollView.hasVerticalScroller = false
    scrollView.documentView = NSView(frame: NSRect(x: 0, y: 0, width: documentWidth, height: 80))
    scrollView.layoutSubtreeIfNeeded()
    return scrollView
}

private func isApproximatelyEqual(_ lhs: CGFloat, _ rhs: CGFloat, tolerance: CGFloat = 0.001) -> Bool {
    abs(lhs - rhs) <= tolerance
}

private func isBack(_ direction: NavigationStackDirection?) -> Bool {
    guard let direction else {
        return false
    }

    if case .back = direction {
        return true
    }

    return false
}

private func isForward(_ direction: NavigationStackDirection?) -> Bool {
    guard let direction else {
        return false
    }

    if case .forward = direction {
        return true
    }

    return false
}

private func makeScrollWheelEvent(
    deltaX: Int32,
    deltaY: Int32 = 0,
    phase: NSEvent.Phase = [],
    momentumPhase: NSEvent.Phase = [],
    location: NSPoint? = nil
) -> NSEvent {
    TestScrollWheelEvent(
        deltaX: CGFloat(deltaX),
        deltaY: CGFloat(deltaY),
        phase: phase,
        momentumPhase: momentumPhase,
        location: location ?? .zero
    )
}

private final class TestScrollWheelEvent: NSEvent {
    private let eventDeltaX: CGFloat
    private let eventDeltaY: CGFloat
    private let eventPhase: NSEvent.Phase
    private let eventMomentumPhase: NSEvent.Phase
    private let eventLocation: NSPoint

    init(deltaX: CGFloat, deltaY: CGFloat, phase: NSEvent.Phase, momentumPhase: NSEvent.Phase, location: NSPoint) {
        self.eventDeltaX = deltaX
        self.eventDeltaY = deltaY
        self.eventPhase = phase
        self.eventMomentumPhase = momentumPhase
        self.eventLocation = location
        super.init()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var type: NSEvent.EventType {
        .scrollWheel
    }

    override var locationInWindow: NSPoint {
        eventLocation
    }

    override var scrollingDeltaX: CGFloat {
        eventDeltaX
    }

    override var scrollingDeltaY: CGFloat {
        eventDeltaY
    }

    override var hasPreciseScrollingDeltas: Bool {
        true
    }

    override var phase: NSEvent.Phase {
        eventPhase
    }

    override var momentumPhase: NSEvent.Phase {
        eventMomentumPhase
    }
}

#endif
