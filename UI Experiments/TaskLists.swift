//
//  TaskLists.swift
//  UI Experiments
//
//  Created by Carter Ewen on 8/16/26.
//

import SwiftData
import SwiftUI

// The file is in three parts, in this order: what a task is, the state that owns
// each part of the experience, and the views that read it.
//
// Every concern has exactly one owner, and no owner reaches sideways into
// another's business:
//
//   TaskData     the tasks and the orders they sit in — content, nothing else
//   Measurements what the views reported about themselves — heights, geometry
//   Scrollers    the UIKit scroll views, for the two things SwiftUI can't say
//   ZoomModel    navigation: which side of the zoom is showing, and which page
//   DragModel    the row a finger is carrying, and the reordering it causes
//   PullModel    the pull past the top of a list, and when it comes good
//   EditorModel  editing: the drafts, and which field has the caret
//
// Where two of them meet, they meet in `TaskListsModel` and nowhere else. It
// owns all eight, and the rules that span them — a pull reaching for a composer,
// a zoom taking the keyboard away, a page change carrying a held row with it —
// are its whole job. Nothing else in the file coordinates anything.
//
// The views own no state of their own beyond what SwiftUI insists on holding
// (`@FocusState`), and make no decisions. They read the models and draw what
// they find.

// MARK: - Content

/// What every model outside the store keys its business off: a row's own UUID,
/// deliberately not SwiftData's `persistentModelID`. That one is temporary until
/// the insert is saved and takes a different value afterwards, which would leave
/// every dictionary here — heights, drafts, the carried row — holding an ID that
/// no longer names anything.
private typealias ItemID = UUID

@Model
private final class TaskItem {
    var uid: ItemID = ItemID()
    var title: String = ""
    /// Where the row sits in the global list. SwiftData keeps no order of its
    /// own, so the global order is a stored number, restamped whenever a drag
    /// rearranges it — see `TaskData.resequence`.
    var order: Int = 0

    init(title: String, order: Int) {
        uid = ItemID()
        self.title = title
        self.order = order
    }
}

@Model
private final class TaskList {
    var title: String = ""
    var order: Int = 0
    /// The rows this list holds, in the order it shows them — stored as the
    /// items' own UUIDs rather than as a to-many relationship. A relationship
    /// makes no promise about order, and a row can be in several lists at once
    /// with a different place in each, so the order has to belong to the list.
    var itemIDs: [ItemID] = []

    init(title: String, order: Int, itemIDs: [ItemID]) {
        self.title = title
        self.order = order
        self.itemIDs = itemIDs
    }
}

/// The store the tasks live in, and the sample that fills it the first time.
private enum TaskStorage {
    /// One container for the whole experiment, and one for previews to scribble
    /// in without touching what the app is keeping. Both are lazy, so the disk
    /// is only opened if the screen is: the view's initialiser reads one of
    /// these, and a view's initialiser runs every time its parent redraws.
    @MainActor static let shared: ModelContainer = container(inMemory: false)
    @MainActor static let preview: ModelContainer = container(inMemory: true)

    private static func container(inMemory: Bool) -> ModelContainer {
        do {
            return try ModelContainer(
                for: TaskItem.self, TaskList.self,
                configurations: ModelConfiguration(
                    isStoredInMemoryOnly: inMemory
                )
            )
        } catch {
            fatalError("Could not open the task store: \(error)")
        }
    }

    /// Long titles next to short ones, rows in two lists at once, and rows in
    /// none — the three things the layers disagree about, so none of them can be
    /// got right by accident.
    ///
    /// Only ever run into an empty store: after that the store is the truth, and
    /// a seed that ran again would put the samples back after they were deleted.
    @MainActor
    static func seed(_ context: ModelContext) {
        let titles = [
            "Clear the inbox",
            "Plan the next sprint, and write up the three things that went "
                + "sideways in this one",
            "Book flights",
            "Write the standup notes",
            "Pick up groceries",
            "Fix the login flow",
            "Read saved article",
            "Finish the migration, then drop the three tables nothing has read "
                + "from since March",
            "Call the dentist back",
            "Water the plants",
            "Review the pull request",
            "Renew the passport",
            "Send the invoice",
            "Swap next week's on-call",
            "Put the laundry on",
            "Read the design spec and leave comments on the parts that "
                + "contradict the onboarding flow",
            "Book a squash court",
            "Replace the smoke alarm battery",
            "Try the braised leeks recipe",
            "Sort out the backup drive",
            "Return the concert tickets",
            "Finish the essay about attention",
        ]

        let items = titles.enumerated().map { TaskItem(title: $1, order: $0) }
        for item in items { context.insert(item) }

        func ids(_ indices: [Int]) -> [ItemID] { indices.map { items[$0].uid } }

        let lists = [
            TaskList(title: "Work", order: 0, itemIDs: ids([1, 10, 5, 3, 7, 13, 15, 12])),
            TaskList(title: "Personal", order: 1, itemIDs: ids([4, 2, 8, 11, 9, 14, 17])),
            TaskList(title: "Errands", order: 2, itemIDs: ids([4, 11, 20, 17])),
            TaskList(title: "Reading", order: 3, itemIDs: ids([6, 15, 21, 18])),
        ]
        for list in lists { context.insert(list) }

        try? context.save()
    }
}

/// Which column something belongs to: the global list, or one page of the pager.
/// Every model keys its own business off this, so a row's height, a list's
/// scroll position, a draft and a pull all say "which list" the same way.
private enum ColumnID: Hashable {
    case global
    case list(Int)
}

/// Everything that can hold the caret: a row's own title field, or the composer
/// at the bottom of one column. One namespace for both, because there is one
/// caret and the two kinds of field take turns holding it.
private enum FieldID: Hashable {
    case row(ItemID)
    case composer(ColumnID)
}

// MARK: - Shared constants

/// The two values more than one type has to agree on. Everything else in the
/// file is a number at the one place that reads it.

/// The screen the drag happens on. Everything a finger does is in here: the
/// carried row is drawn in it and the touch is converted into it, so the lists
/// can scroll underneath without any of it moving.
private let dragSpace = "tasklists"

/// Rows moving aside for one being carried over them. Shared because a drag
/// starts the move and the column animates its order arriving.
private let reorderAnimation: Animation = .snappy(duration: 0.25, extraBounce: 0)

// MARK: - State: content

/// The tasks, and the orders they sit in. The single source of truth for what
/// exists; it knows nothing about screens, fingers or keyboards.
///
/// This is `@Query`'s job, done where `@Query` cannot go. A query is a property
/// wrapper on a view, and the things that ask for this data are not views: a
/// drag reorders from inside a gesture callback, and reads the order sixty times
/// a second while it does. So the query is written out longhand — fetch once,
/// keep the arrays, keep them in step as they are written to — and the views
/// read them through the same model everything else does.
///
/// The context is the container's own `mainContext`, which autosaves, so nothing
/// here saves by hand.
@MainActor
@Observable
private final class TaskData {
    private(set) var items: [TaskItem] = []
    private(set) var lists: [TaskList] = []

    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context

        let empty = (try? context.fetchCount(FetchDescriptor<TaskItem>())) == 0
        if empty { TaskStorage.seed(context) }

        items =
            (try? context.fetch(
                FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.order)])
            )) ?? []
        lists =
            (try? context.fetch(
                FetchDescriptor<TaskList>(sortBy: [SortDescriptor(\.order)])
            )) ?? []
    }

    func item(_ id: ItemID) -> TaskItem? {
        items.first { $0.uid == id }
    }

    /// One column's rows, in the order it shows them. Both kinds of column are
    /// just an order over the same store: the global list is the store's own,
    /// and a page is the IDs that list holds.
    func order(in column: ColumnID) -> [ItemID] {
        switch column {
        case .global:
            items.map(\.uid)
        case .list(let index):
            lists.indices.contains(index) ? lists[index].itemIDs : []
        }
    }

    func rows(in column: ColumnID) -> [TaskItem] {
        switch column {
        case .global: items
        case .list: order(in: column).compactMap(item)
        }
    }

    func title(of column: ColumnID) -> String {
        switch column {
        case .global:
            "All"
        case .list(let index):
            lists.indices.contains(index) ? lists[index].title : "All"
        }
    }

    /// Takes a draft and makes a row of it, in the column it was typed in. The
    /// store's order is the global order, so a new row goes on the end of it
    /// either way — the composer is the last row of every column, and the row it
    /// makes lands where it was typed.
    ///
    /// Blank drafts are dropped rather than turned into an empty row.
    func add(_ title: String, to column: ColumnID) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        let item = TaskItem(title: title, order: (items.last?.order ?? -1) + 1)
        context.insert(item)
        items.append(item)

        if case .list(let list) = column, lists.indices.contains(list) {
            lists[list].itemIDs.append(item.uid)
        }
    }

    /// Takes a row out of the store, and out of every list that was holding it.
    /// The one thing in the file that makes an ID stale, which is why it is worth
    /// saying plainly: after this, `item(_:)` answers nothing for that ID and
    /// every layer keyed on it has to let go — see `TaskListsModel.delete`.
    func delete(_ id: ItemID) {
        guard let item = item(id) else { return }

        for list in lists where list.itemIDs.contains(id) {
            list.itemIDs.removeAll { $0 == id }
        }
        items.removeAll { $0.uid == id }
        context.delete(item)
    }

    /// Stamps the global order back onto the rows. SwiftData keeps no order of
    /// its own, so `order` is where the global one lives and this is the only
    /// thing that writes it.
    private func resequence(_ order: [TaskItem]) {
        for (position, item) in order.enumerated() where item.order != position {
            item.order = position
        }
        items = order
    }

    /// Moves a row within one column, which is the only kind of move there is.
    /// The global list reorders the store's own order; a page reorders only its
    /// own IDs, so shuffling a list says nothing about where its rows sit in the
    /// global one, or in any other list they also belong to.
    func move(in column: ColumnID, from source: Int, to destination: Int) {
        switch column {
        case .global:
            var order = items
            order.insert(order.remove(at: source), at: destination)
            resequence(order)
        case .list(let list):
            guard lists.indices.contains(list) else { return }
            var ids = lists[list].itemIDs
            ids.insert(ids.remove(at: source), at: destination)
            lists[list].itemIDs = ids
        }
    }

    /// Takes a row out of one list and puts it into another at a given slot. The
    /// only thing in the file that moves an item between lists, and it is only
    /// ever a carried row doing it — see `DragModel.followPage`.
    ///
    /// A row that is already in the destination — items can be in several lists
    /// at once — is taken out first, so a transfer moves it rather than doubling
    /// it up.
    func transfer(
        _ id: ItemID,
        from source: Int,
        to destination: Int,
        at slot: Int
    ) {
        guard lists.indices.contains(source),
              lists.indices.contains(destination)
        else { return }

        lists[source].itemIDs.removeAll { $0 == id }
        var ids = lists[destination].itemIDs
        ids.removeAll { $0 == id }
        ids.insert(id, at: min(max(slot, 0), ids.count))
        lists[destination].itemIDs = ids
    }
}

// MARK: - State: measurements

/// What the views reported about themselves: how tall each row turned out, and
/// where each column is sitting. Every piece of arithmetic over that geometry
/// lives here too, so the drag, the pull, the flying rows and the title are all
/// reading one set of numbers rather than each deriving its own.
///
/// It measures; it decides nothing. Orders arrive as parameters, because the
/// order a column is in belongs to `TaskData`.
@MainActor
@Observable
private final class Measurements {
    /// What a column reports about itself: which stretch of its content is
    /// showing, and how much of it there is. Everything the auto-scroll needs to
    /// know about where it can go, in the content's own coordinates.
    struct Pane: Equatable {
        /// The content showing at the top of the visible area.
        var top: CGFloat = 0
        /// How much of the content is showing, insets off — the stretch of it
        /// that comes to rest between the bars.
        var height: CGFloat = 0
        /// How much further it runs on under the bar at the bottom.
        var overhang: CGFloat = 0
        /// Where the column's content begins on the screen the drag happens on.
        /// Measured by the column rather than worked out from the scroller's
        /// insets — the one number tying a list's coordinates to that screen,
        /// with no assumption in it that a toolbar can break.
        var origin: CGFloat = 0

        /// The bottom of the list as a hand meets it. The bar down there floats
        /// over the rows rather than ending them, so the edge a finger is
        /// heading for is the bottom of the screen — not the line the content
        /// happens to stop resting at, which is behind the bar and invisible.
        var bottom: CGFloat { top + height + overhang }

        /// The two conversions the drag runs on, and between them the whole of
        /// how a finger on the screen and a slot in a list are the same place.
        func content(of screenY: CGFloat) -> CGFloat { screenY - origin }
        func screen(of contentY: CGFloat) -> CGFloat { contentY + origin }
    }

    /// Every column's pane, including the pages nobody is looking at. All of
    /// them are kept, rather than one for whichever list is live, because the
    /// flying rows need both ends of the journey at once — and because keeping
    /// them means no list has to be scrolled back to the top behind the zoom.
    private var panes: [ColumnID: Pane] = [:]

    /// Every row's measured height. The one measurement a reorder leaves alone —
    /// rows move past each other without any of them resizing — so both the
    /// stacks and the drag are arithmetic over numbers that hold still.
    private(set) var heights: [ItemID: CGFloat] = [:]

    func pane(_ column: ColumnID) -> Pane { panes[column] ?? Pane() }

    /// The scroll geometry, which arrives without the origin the column measures
    /// — so those two are written separately and read as one.
    func report(_ geometry: Pane, in column: ColumnID) {
        panes[column, default: Pane()].top = geometry.top
        panes[column, default: Pane()].height = geometry.height
        panes[column, default: Pane()].overhang = geometry.overhang
    }

    func setOrigin(_ y: CGFloat, in column: ColumnID) {
        panes[column, default: Pane()].origin = y
    }

    func setHeight(_ id: ItemID, _ height: CGFloat) {
        heights[id] = height
    }

    func height(_ id: ItemID) -> CGFloat { heights[id] ?? 0 }

    /// A deleted row's height, which nothing will report again.
    func forget(_ id: ItemID) {
        heights[id] = nil
    }

    /// The top of a row's slot: the running sum of everything above it. The same
    /// geometry the flying stacks are built from, over the same heights.
    func stackTop(of id: ItemID, in order: [ItemID]) -> CGFloat {
        guard let index = order.firstIndex(of: id) else { return 0 }
        return order.prefix(index).reduce(0) { $0 + height($1) }
    }

    /// Which row a press landed on: `stackTop` run backwards, over the same
    /// heights. The column asks rather than telling, because the press is held
    /// by the column and not by any one row — see `PressDragGesture`.
    ///
    /// Nothing above the first row and nothing past the last one, which is the
    /// composer and the slack under it. Both come back empty, and a press there
    /// picks up nothing at all.
    func row(
        at screenY: CGFloat,
        in column: ColumnID,
        order: [ItemID]
    ) -> ItemID? {
        let y = pane(column).content(of: screenY)
        guard y >= 0 else { return nil }

        var top: CGFloat = 0
        for id in order {
            let height = height(id)
            if y < top + height { return id }
            top += height
        }
        return nil
    }

    /// Which slot a height belongs in, over an order the row is not in yet: the
    /// first row whose middle it hasn't reached, or the end. Deliberately the
    /// plain answer, with none of the reorder's hysteresis — there is no
    /// previous slot in this list to be sticky about, and the arrangement it
    /// lands on is one the reorder then leaves alone.
    func slot(for middle: CGFloat, in order: [ItemID]) -> Int {
        var y: CGFloat = 0
        for (index, id) in order.enumerated() {
            let height = height(id)
            if middle < y + height / 2 { return index }
            y += height
        }
        return order.count
    }
}

// MARK: - State: scrollers

/// The scroll views themselves, one per column. Held for the two things SwiftUI
/// has no way to say: that one particular finger is spoken for, and that a list
/// should move without one.
///
/// Deliberately not observable. Nothing about a view's identity is state to
/// derive from — the models that use it are the ones with something to say.
@MainActor
private final class Scrollers {
    /// A scroller held without being kept alive. Views belong to the hierarchy
    /// that made them; what is held here is only a way to reach one while it is
    /// still on screen.
    private struct Weak {
        weak var view: UIScrollView?
    }

    private var columns: [ColumnID: Weak] = [:]

    func register(_ scroller: UIScrollView, for column: ColumnID) {
        columns[column] = Weak(view: scroller)
    }

    func scroller(for column: ColumnID) -> UIScrollView? {
        columns[column]?.view
    }

    /// Leaves one finger out of a list's scrolling: the one carrying a row, or
    /// the one pushing one aside.
    ///
    /// That finger is already being tracked by the list's own pan — it has been
    /// on the glass since before we knew what it was doing — so the list would
    /// scroll to it the moment it moved. This says so precisely: one touch,
    /// disregarded by the recognizer, with everything else about it left alone.
    /// Nothing is switched off and nothing is reset, so a second finger meets a
    /// scroller that has been running the whole time and needs no fresh start.
    ///
    /// Said per touch, and forgotten with it. A failure requirement would say
    /// the same thing permanently, and permanently is too long: SwiftUI rebuilds
    /// a recognizer whenever it feels like it, and a list left waiting on one
    /// that no longer has a view waits for something that can never happen.
    func ignore(_ touch: UITouch, in event: UIEvent, for column: ColumnID) {
        scroller(for: column)?.panGestureRecognizer.ignore(touch, for: event)
    }

    /// Stops a list wherever it is, including gliding on after a finger has left
    /// it — a list still moving underneath a transition would be dealing the
    /// flying rows a different answer every frame.
    func stop(_ column: ColumnID) {
        guard let scroller = scroller(for: column) else { return }
        scroller.setContentOffset(scroller.contentOffset, animated: false)
    }

    /// The one place a list is moved without a finger on it. Moved by hand,
    /// through the scroller itself: a `ScrollPosition` binding holds the list at
    /// whatever was last put there, and would spend a drag arguing with the
    /// finger trying to scroll it.
    ///
    /// Held to its ends by the scroller rather than by what it last reported. A
    /// report is a frame old, and a step measured from where the list used to be
    /// is a step too far — sixty of those a second is how a list ends up
    /// scrolled well past its own bottom.
    func scroll(by delta: CGFloat, in column: ColumnID) {
        guard let scroller = scroller(for: column) else { return }
        let inset = scroller.adjustedContentInset

        let first = -inset.top
        let last = max(
            first,
            scroller.contentSize.height + inset.bottom - scroller.bounds.height
        )

        scroller.contentOffset.y = min(
            max(scroller.contentOffset.y + delta, first),
            last
        )
    }
}

// MARK: - State: navigation

/// Where the experience is: which side of the zoom is showing, how far through
/// it is, and which page the pager is on. The whole of navigation, and nothing
/// else — what may start a transition is asked elsewhere, by whoever knows.
///
/// Four stored values, and none of the four can be dropped for a formula over
/// the others. `progress` holds the pinch's *target* rather than the frame
/// SwiftUI is drawing, which is why `isTransitioning` has to be its own flag: it
/// ends when the animation lands, and the target reaches its destination the
/// instant the settle is asked for.
@MainActor
@Observable
private final class ZoomModel {
    /// Which side of the zoom this has settled on — and, with `page`, the whole
    /// of where it is. A route enum here would only ever be this bool paired
    /// with the page it already keeps.
    private(set) var isOnLists = false
    /// Where the lists have got to between one page and the next, as a fraction
    /// of a page: 1.4 is two fifths of the way from the second list to the
    /// third. The strip in the bottom bar reports this as it is scrolled, so the
    /// lists move with the finger on the strip rather than arriving once it has
    /// come to rest.
    ///
    /// Kept across a trip out to the global list and back, so returning lands on
    /// the list you left rather than the first one.
    private(set) var pageProgress: CGFloat = 0

    /// Which list is being shown: the one the slide has got nearest to. Derived
    /// rather than kept, because a stored page is the same fact written down
    /// twice, and the two can then disagree.
    var page: Int { Int(pageProgress.rounded()) }

    func slide(to progress: CGFloat) {
        pageProgress = progress
    }
    /// 0 = global list, 1 = the lists pager. Scrubbed by the pinch.
    private(set) var progress: CGFloat = 0
    /// True while the flying layer owns the screen instead of a real list.
    private(set) var isTransitioning = false

    /// Bumped whenever something takes ownership of the zoom. A settle captures
    /// it and stands down if it no longer matches — which a comparison of states
    /// can't stand in for, since a pinch that goes out and comes back leaves the
    /// zoom looking exactly as the stale settle expects to find it.
    private var generation = 0

    /// The zoom's one spring, tracking and landing alike. A real spring rather
    /// than `.interactiveSpring`, which is tuned to sit still under a finger and
    /// so arrives at the release with no momentum to land on.
    private static let spring: Animation = .spring(duration: 0.36, bounce: 0.3)

    private let scrollers: Scrollers

    init(scrollers: Scrollers) {
        self.scrollers = scrollers
    }

    /// The column on screen, which is what everything derived from "where you
    /// are" is asked about.
    var column: ColumnID { isOnLists ? .list(page) : .global }

    /// Where the zoom comes to rest on the side it is settled on. Both the
    /// pinch's origin and the landing it is handed.
    private var restingProgress: CGFloat { isOnLists ? 1 : 0 }

    func pinchChanged(_ magnification: CGFloat) {
        // 2.6 is the finger travel that covers the whole 0 → 1 transition.
        let raw = restingProgress + log(magnification) / log(2.6)
        let target = min(max(raw, 0), 1)
        // Pinching further into the endpoint we are already at has nowhere to go.
        guard isTransitioning || target != restingProgress else { return }

        beginTransition()
        withAnimation(Self.spring) { progress = target }
    }

    /// Where the pinch left the zoom decides it, unless it was still moving when
    /// it was let go of — a pinch tossed towards one side goes there, however
    /// little of the distance it had covered. Which is the same judgement a
    /// finger makes of a scroll it flicks and lets go.
    func pinchEnded(speed: CGFloat) {
        guard isTransitioning else { return }

        if abs(speed) > 1 {
            settle(toLists: speed > 0)
        } else {
            // Under half either way, so a pinch is committed by the time it
            // looks committed rather than having to be seen all the way through.
            settle(toLists: progress >= (isOnLists ? 0.58 : 0.42))
        }
    }

    /// The same landing a pinch release runs, without the gesture.
    func toggle() {
        beginTransition()
        settle(toLists: !isOnLists)
    }

    /// Takes ownership of the zoom. Every settle is preceded by one of these, so
    /// bumping the generation here is the whole guard: a settle still in flight
    /// stands down rather than clearing `isTransitioning` under whoever took
    /// over — a finger that picked the zoom back up mid-landing, usually.
    private func beginTransition() {
        generation += 1
        isTransitioning = true

        // Whatever the lists were doing, they stop here. The rows fly from where
        // the two stacks say they are, and those numbers have to hold still.
        scrollers.stop(.global)
        scrollers.stop(.list(page))
    }

    private func settle(toLists: Bool) {
        let generation = self.generation

        // Plain assignment, deliberately animatable. Both real layers are
        // already hidden behind `isTransitioning`, so nothing visual rides on
        // this except the title — and suppressing animation would take its
        // content transition down with it.
        isOnLists = toLists

        // The same spring the gesture tracks with: the release is not a separate
        // motion, it is the one already in flight being handed its destination.
        // A moving spring handed a new target arrives carrying the speed the
        // pinch left it with, so the rows land the way a spring lands rather
        // than stopping dead on their slot.
        //
        // Which is also why this waits for `.removed` and not
        // `logicallyComplete`: the settling is the motion here, not a tail to be
        // trimmed, and cutting to the real lists early would swap it out mid-air.
        withAnimation(Self.spring) {
            progress = restingProgress
        } completion: { [self] in
            guard generation == self.generation else { return }
            withTransaction(Transaction(animation: nil)) {
                isTransitioning = false
            }
        }
    }
}

// MARK: - State: dragging

/// The row a finger is carrying, and every consequence of carrying it: the
/// reorder under it, the list sliding when it nears an end, and the transfer
/// when another list is swiped underneath.
///
/// The order it rearranges lives in `TaskData` and the geometry it reads lives
/// in `Measurements`, so this holds only what a drag itself is.
@MainActor
@Observable
private final class DragModel {
    /// A row a finger has picked up, held on screen rather than in the list it
    /// came out of. That is what lets the list scroll under it: the row is where
    /// the finger is, and scrolling doesn't move fingers.
    struct Carried {
        let id: ItemID
        /// The column the row is currently over. It starts as the one the row
        /// was picked up in and follows the pager from there — swiping to
        /// another list while carrying a row is how a row changes lists.
        var column: ColumnID
        let width: CGFloat
        let height: CGFloat
        /// Where on the row the finger took hold.
        let grab: CGSize
        /// Where the finger came down.
        let startTouchY: CGFloat
        /// Where the row is drawn, on screen. It follows the finger, except on
        /// the drop, which is the one thing that puts it anywhere else.
        var origin: CGPoint
        var isLifted = false

        /// Whether the row has been carried anywhere yet. A row picked up at the
        /// top or the bottom of the screen is already inside an end zone, and
        /// without this the list would set off the instant it was touched —
        /// under a finger that has done nothing but hold still.
        var hasTravelled: Bool {
            abs(origin.y + grab.height - startTouchY) > DragModel.wake
        }
    }

    private(set) var carried: Carried?

    /// How far a row has to be carried before the list will move for it, so a
    /// row picked up inside an end zone is picked up rather than sent scrolling.
    private static let wake: CGFloat = 12
    /// How near an end of the list the finger has to be before the list starts
    /// sliding under the row it is holding, and how far it slides per tick held
    /// right at the edge. In between, proportionally less.
    private static let edge: CGFloat = 72
    private static let step: CGFloat = 12
    private static let tick: Duration = .milliseconds(16)

    /// Runs for exactly as long as a drag does.
    @ObservationIgnored private var autoScroll: Task<Void, Never>?

    private let data: TaskData
    private let measure: Measurements
    private let scrollers: Scrollers
    private let zoom: ZoomModel

    init(
        data: TaskData,
        measure: Measurements,
        scrollers: Scrollers,
        zoom: ZoomModel
    ) {
        self.data = data
        self.measure = measure
        self.scrollers = scrollers
        self.zoom = zoom
    }

    // MARK: Derived

    var isActive: Bool { carried != nil }

    func isCarrying(_ id: ItemID, in column: ColumnID) -> Bool {
        carried?.id == id && carried?.column == column
    }

    /// Where the carried row is drawn.
    ///
    /// A row is taken hold of wherever the finger happened to land on it, and
    /// comes up hanging from its own middle instead — so the row moves into the
    /// hand as it is picked up, rather than being dragged around by one corner.
    /// The two ends of that are `grab` and half a row, and `isLifted` crossing
    /// between them is what carries the row over. The same on both axes: it is
    /// the same act of picking something up.
    ///
    /// Nothing stops it on either axis: a row held past the end of the list is
    /// still reordering, still scrolling, and still being carried, and one that
    /// had stopped moving while all of that went on would just look dropped.
    var point: CGPoint {
        guard let carried else { return .zero }
        let hang =
            carried.isLifted
            ? CGSize(width: carried.width / 2, height: carried.height / 2)
            : carried.grab

        return CGPoint(
            x: carried.origin.x + carried.grab.width - hang.width,
            y: carried.origin.y + carried.grab.height - hang.height
        )
    }

    /// The middle of the carried row, in the coordinates of the list it is over.
    /// Both the reorder and the auto-scroll are judged on it, and on nothing
    /// else — so the row changes places and the list sets off by the same
    /// reckoning of where the row has got to.
    private var middle: CGFloat {
        guard let carried else { return 0 }
        return measure.pane(carried.column).content(of: point.y)
            + carried.height / 2
    }

    /// Falling back to shutting a scroller off outright, for the case where it
    /// was never found and so was never made to forget anything. Better a list
    /// that won't scroll mid-drag than one being dragged and scrolled by the
    /// same finger.
    func mustLockScroll(in column: ColumnID) -> Bool {
        isActive && scrollers.scroller(for: column) == nil
    }

    func ignoreForScrolling(_ touch: UITouch, in event: UIEvent) {
        guard let carried else { return }
        scrollers.ignore(touch, in: event, for: carried.column)
    }

    // MARK: The drag

    /// Nothing is picked up mid-zoom. A finger resting on a row while the other
    /// hand pinches is holding a press like any other, and it comes good in the
    /// middle of a transition — starting a drag on a layer that is on its way
    /// off the screen, whose auto-scroll then runs against a list nobody is
    /// looking at.
    ///
    /// A press that lands on no row — the composer, or the slack below it —
    /// picks up nothing, and the press goes on to do nothing for the rest of the
    /// touch: the decision is made here, once, and `changed` has no row to move
    /// if this didn't find one.
    func begin(in column: ColumnID, width: CGFloat, touch: CGPoint) {
        guard !zoom.isTransitioning, carried == nil else { return }
        let order = data.order(in: column)
        guard let id = measure.row(at: touch.y, in: column, order: order) else {
            return
        }
        let top = measure.pane(column)
            .screen(of: measure.stackTop(of: id, in: order))

        carried = Carried(
            id: id,
            column: column,
            width: width,
            height: measure.height(id),
            grab: CGSize(width: touch.x, height: touch.y - top),
            startTouchY: touch.y,
            origin: CGPoint(x: 0, y: top)
        )

        // Next turn of the loop, not this one: a view inserted and changed in
        // the same transaction has no previous frame to animate from, so a row
        // lifted the instant it appears would simply be lifted, never seen to
        // lift.
        Task { withAnimation(reorderAnimation) { carried?.isLifted = true } }

        startAutoScroll()
    }

    func changed(touch: CGPoint) {
        guard var carried else { return }
        carried.origin = CGPoint(
            x: touch.x - carried.grab.width,
            y: touch.y - carried.grab.height
        )
        self.carried = carried
        reorder()
    }

    /// Home is the slot the row now owns, which the rows that moved aside have
    /// already made for it — so the drop is the row catching up to a place that
    /// is waiting for it.
    func end() {
        guard let carried else { return }
        stopAutoScroll()

        let home = measure.pane(carried.column).screen(
            of: measure.stackTop(
                of: carried.id,
                in: data.order(in: carried.column)
            )
        )

        // Back to the column it came out of, on both axes: the slot it now owns,
        // and the edge every row is lined up against.
        withAnimation(reorderAnimation) {
            self.carried?.origin = CGPoint(x: 0, y: home)
            self.carried?.isLifted = false
        } completion: {
            self.carried = nil
        }
    }

    /// A carried row reorders when it moves, and equally when the list moves
    /// under it — by the auto-scroll, or by the other hand. Both arrive at the
    /// same reckoning, so neither needs to know about the other.
    func listMoved(in column: ColumnID) {
        guard carried?.column == column else { return }
        reorder()
    }

    /// The strip has brought another list under a row a finger is holding, so
    /// the row goes with it: out of the list it was over and into the one now
    /// there. The row never left the finger, only the list beneath it changed —
    /// which is still how a row is moved between lists, now that it is the other
    /// hand on the tab strip rather than on the page.
    ///
    /// It lands at the slot its own middle picks out rather than at either end,
    /// so a row carried across arrives where it looks like it is.
    func followPage(to destination: Int) {
        guard var carried, case .list(let source) = carried.column,
              source != destination
        else { return }

        // Read before anything moves. It is measured off the row on screen and
        // the list's own origin, neither of which a reshuffle touches, but the
        // slot it picks out is over the destination's order as it stands now.
        let middle = self.middle
        let ids = data.order(in: .list(destination)).filter { $0 != carried.id }

        data.transfer(
            carried.id,
            from: source,
            to: destination,
            at: measure.slot(for: middle, in: ids)
        )

        carried.column = .list(destination)
        self.carried = carried
    }

    /// The carried row takes the next row's place once its middle has come down
    /// past that row's middle, and gives it back when it goes back up past it.
    /// Those are two different lines, a whole row apart: the row it displaced
    /// has meanwhile moved up into the slot the carried row left, taking its
    /// middle with it. That gap is the whole of the stability here — a finger
    /// resting on a boundary is never resting on both sides of one.
    private func reorder() {
        guard let carried else { return }
        var order = data.order(in: carried.column)
        guard let source = order.firstIndex(of: carried.id) else { return }

        // Everything but the carried row, which is the one arrangement a drag
        // can't disturb: those rows keep their order however far it travels.
        order.remove(at: source)
        var tops: [CGFloat] = []
        var y: CGFloat = 0
        for id in order {
            tops.append(y)
            y += measure.height(id)
        }

        let middle = self.middle
        var destination = source

        while destination < order.count,
            middle > tops[destination] + measure.height(order[destination]) / 2
                + carried.height
        {
            destination += 1
        }
        while destination > 0,
            middle < tops[destination - 1]
                + measure.height(order[destination - 1]) / 2
        {
            destination -= 1
        }

        guard destination != source else { return }
        data.move(in: carried.column, from: source, to: destination)
    }

    // MARK: Auto-scroll

    /// A row held near either end of the list slides the list under itself,
    /// which is the only way to reach a slot that is off screen while the finger
    /// is spoken for.
    ///
    /// Nothing has to be put right afterwards. The row is drawn on screen and
    /// the finger hasn't moved, so scrolling leaves it exactly where it is — all
    /// that changes is which part of the list is underneath, which the next
    /// reorder reads for itself.
    private func startAutoScroll() {
        autoScroll?.cancel()
        autoScroll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.tick)
                guard let self, !Task.isCancelled else { return }
                autoScrollTick()
            }
        }
    }

    private func stopAutoScroll() {
        autoScroll?.cancel()
        autoScroll = nil
    }

    private func autoScrollTick() {
        guard let carried, carried.hasTravelled, !zoom.isTransitioning else {
            return
        }
        let pane = measure.pane(carried.column)

        // How far into either end zone the row is, 0…1, and so how fast the
        // list goes: just inside it barely creeps, hard against the edge runs.
        // Carried clear off the end it reads past 1, and is held there — full
        // speed is full speed.
        //
        // Both ends are measured from the row's middle, which is where the
        // finger is holding it. Measuring each end from the nearer edge of the
        // row instead puts the two zones half a row apart: the bottom one would
        // begin a whole row's height before the top one did, which is the same
        // hand at two different distances from the edge.
        let middle = self.middle
        let above = (pane.top + Self.edge - middle) / Self.edge
        let below = (middle - (pane.bottom - Self.edge)) / Self.edge

        var rate: CGFloat = 0
        if above > 0 {
            rate = -min(above, 1)
        } else if below > 0 {
            rate = min(below, 1)
        }
        guard rate != 0 else { return }

        // How far it goes is this one's business; how far it may go is the
        // scroller's. The reorder that follows is neither's: the list is about
        // to report where it got to, and a row reorders on that.
        scrollers.scroll(by: rate * Self.step, in: carried.column)
    }
}

// MARK: - State: pulling

/// The pull past the top of a list: how far it has got, and the moment it comes
/// good. What a pull is *for* is not its business — it says a list was pulled,
/// and `TaskListsModel` decides what that means.
@MainActor
@Observable
private final class PullModel {
    /// A pull that has carried far enough to be meant. Counted rather than set,
    /// so two pulls in a row on the same list are two events and not one.
    struct Request: Equatable {
        var column: ColumnID
        var count: Int
    }

    private(set) var request: Request?

    /// The lists whose current pull has already fired, so it fires once and
    /// stays fired until the list comes back to rest.
    private var fired: Set<ColumnID> = []
    /// The lists a hand took hold of while they were sitting at their top, and
    /// has held at or above it ever since — the only ones a pull can be made on.
    /// Kept across the release, so the label stays through the spring back: the
    /// finger has left by then, and asking again would answer no.
    private var grabs: Set<ColumnID> = []
    private var count = 0

    /// How far the list has to be pulled past its top before the composer is
    /// reached for. Well short of a refresh control's throw: there is nothing to
    /// fetch and nothing to wait for, so the pull only has to be deliberate —
    /// far enough that a bounced flick doesn't summon a keyboard, no further.
    private static let trigger: CGFloat = 44
    /// How far back the list has to come before another pull counts. Keeps one
    /// long pull from firing again every time it wobbles across the line.
    private static let reset: CGFloat = 10
    /// What counts as a list sitting at its top when a hand arrives on it — the
    /// resting position and a hair either side of it, nothing more. There is one
    /// top: the same 0 the title's collapse is measured from, so a list scrolled
    /// far enough to have shrunk the title is by that fact not at its top, and
    /// cannot be pulled without being brought back first.
    private static let atTop: CGFloat = 1

    private let measure: Measurements

    init(measure: Measurements) {
        self.measure = measure
    }

    /// How far past its top a list is currently held, and nothing if it is
    /// anywhere else. The overscroll a hand is making, read off the same
    /// geometry everything else runs on.
    func depth(in column: ColumnID) -> CGFloat {
        max(0, -measure.pane(column).top)
    }

    /// The pull as the label wears it: 0 → 1 on the way to the trigger and back
    /// down again as the list returns. The same number in both directions, so
    /// the label leaves the way it arrived — the list springing back is the
    /// animation, and there is none of our own to disagree with it.
    ///
    /// Nothing at all for depth no hand made, which is what keeps a flick from
    /// the bottom from flashing a label on its rebound.
    func progress(in column: ColumnID) -> CGFloat {
        guard grabs.contains(column) else { return 0 }
        return min(depth(in: column) / Self.trigger, 1)
    }

    /// Whether this list's pull has been taken — the label's cue to stop being a
    /// promise and start being a fact.
    func hasFired(in column: ColumnID) -> Bool {
        fired.contains(column)
    }

    /// A hand arriving on a list, or leaving it. The one moment the grab is
    /// decided, and the reason it can be decided at all: the phase turns over at
    /// touch-down, before anything has moved, so the position asked about here
    /// is where the list was actually sitting when it was taken hold of.
    ///
    /// `blocked` is a row being carried. The auto-scroll drives this same
    /// offset, and a row carried to the top is not asking for a keyboard.
    func report(_ phase: ScrollPhase, in column: ColumnID, blocked: Bool) {
        switch phase {
        case .tracking, .interacting:
            // A list sitting at its top may be pulled; a list scrolled anywhere
            // else may not, however far a flick then rubber-bands past the top.
            if measure.pane(column).top <= Self.atTop, !blocked {
                grabs.insert(column)
            } else {
                grabs.remove(column)
            }
        case .idle:
            grabs.remove(column)
            fired.remove(column)
        default:
            break
        }
    }

    /// Fires the pull the first time it crosses, and rearms it once the list has
    /// come back up. True on the one call it comes good.
    ///
    /// Depth alone is not a pull, and neither is depth with a hand on it. A
    /// flick that takes a short list to its top rubber-bands past the trigger
    /// with the finger still on the glass; a flick that takes a long one there
    /// rebounds past it with the finger long gone. In both the list *arrived* at
    /// its top rather than starting there, which is the whole of the difference
    /// — so what the depth is measured against is the grab, and the grab is a
    /// question about the top. The same top the title collapses against; there
    /// is only the one.
    func update(in column: ColumnID) -> Bool {
        let top = measure.pane(column).top

        // Carried away from the top, so the hand on this list has stopped making
        // a pull whatever it does next. Rearming takes a fresh grab, which takes
        // coming back to the top first.
        if top > Self.atTop {
            grabs.remove(column)
            fired.remove(column)
            return false
        }

        let depth = -top

        // Shallow again: a second pull without letting go is a second pull.
        if depth <= Self.reset {
            fired.remove(column)
        }

        guard depth >= Self.trigger,
              grabs.contains(column),
              !fired.contains(column)
        else { return false }

        fired.insert(column)
        count += 1
        request = Request(column: column, count: count)
        return true
    }
}

// MARK: - State: editing

/// What is being typed, and where. The composers' drafts live here rather than
/// in the composers themselves so that a draft survives its field being swapped
/// out for a ghost mid-zoom, and `focused` lives here so that something other
/// than a view can ask for the caret — which is the whole of what a pull does.
///
/// A row's own title is not a draft: it is the row, and its field writes
/// straight through to the store. Only the composers hold text that isn't a task
/// yet.
///
/// SwiftUI owns the caret itself; this owns which field should have it. The root
/// view ties the two together, in both directions.
@MainActor
@Observable
private final class EditorModel {
    private(set) var focused: FieldID?
    private var drafts: [ColumnID: String] = [:]

    /// How many drafts have become rows. Counted rather than flagged, so two
    /// rows typed one after the other are two events: the column watches this to
    /// keep the composer in sight as the list grows above it.
    private(set) var committed = 0

    func didCommit() {
        committed += 1
    }

    func draft(in column: ColumnID) -> String { drafts[column] ?? "" }

    func setDraft(_ text: String, in column: ColumnID) {
        drafts[column] = text
    }

    func focus(_ field: FieldID?) {
        focused = field
    }
}

// MARK: - State: the whole

/// The one place the concerns meet. It owns each of them, and holds every rule
/// that spans two — a pull reaching for a composer, a zoom taking the keyboard
/// with it, a page change carrying a held row into another list.
///
/// Views read the model that owns what they are drawing, and call this for the
/// events that are nobody's alone.
@MainActor
@Observable
private final class TaskListsModel {
    let data: TaskData
    let measure: Measurements
    let scrollers: Scrollers
    let zoom: ZoomModel
    let drag: DragModel
    let pull: PullModel
    let editor: EditorModel

    init(context: ModelContext) {
        let data = TaskData(context: context)
        let measure = Measurements()
        let scrollers = Scrollers()
        let zoom = ZoomModel(scrollers: scrollers)

        self.data = data
        self.measure = measure
        self.scrollers = scrollers
        self.zoom = zoom
        drag = DragModel(
            data: data,
            measure: measure,
            scrollers: scrollers,
            zoom: zoom
        )
        pull = PullModel(measure: measure)
        editor = EditorModel()
    }

    // MARK: Derived

    var title: String { data.title(of: zoom.column) }

    /// Where the list on screen is scrolled to, which is all the title's
    /// collapse is measured against — and the one definition of a list's top in
    /// the file.
    var activeScrollY: CGFloat { measure.pane(zoom.column).top }

    /// Nothing to zoom into, or a dragged row already owns the gesture.
    ///
    /// A moving list is no longer a reason to refuse. Two fingers rarely land at
    /// the same instant, so the first one scrolls — and a zoom that stood down
    /// whenever the list was moving could only be started by a pinch that landed
    /// perfectly. It stops the list instead, on the way in.
    private var canZoom: Bool { !drag.isActive && !data.lists.isEmpty }

    // MARK: Events

    /// The strip being scrolled, which is the only thing that moves the lists.
    /// They follow it the whole way rather than jumping when it lands: what the
    /// strip reports is a position between lists, and that position is what the
    /// rail is offset by.
    ///
    /// Crossing from one list to the next is the moment two other things follow.
    /// A row being carried comes along, since the list under it has just
    /// changed.
    func slidePages(to progress: CGFloat) {
        let last = CGFloat(max(data.lists.count - 1, 0))
        let was = zoom.page

        zoom.slide(to: min(max(progress, 0), last))

        guard zoom.page != was else { return }
        drag.followPage(to: zoom.page)
    }

    /// A row picked up. The keyboard goes, because the field it was in is about
    /// to be up in the air under a finger.
    func beginDrag(in column: ColumnID, width: CGFloat, touch: CGPoint) {
        editor.focus(nil)
        drag.begin(in: column, width: width, touch: touch)
    }

    /// A row deleted: out of the store and out of
    /// every list at once, since a task is one thing however many lists it is
    /// filed under. Everything keyed on it lets go here, which is the whole
    /// reason this is the model that owns the delete.
    func delete(_ id: ItemID) {
        if editor.focused == .row(id) { editor.focus(nil) }
        withAnimation(reorderAnimation) {
            data.delete(id)
        }
        measure.forget(id)
    }

    /// One list moved. Three things follow from that, in this order: the
    /// geometry is true, a row being carried reorders against it, and a pull
    /// deep enough to be meant reaches for that list's composer.
    func reportScroll(_ geometry: Measurements.Pane, in column: ColumnID) {
        measure.report(geometry, in: column)
        drag.listMoved(in: column)

        // What a pull is for. The list it fired in comes with it, because a pull
        // on a page that has since been swiped away should still reach the
        // composer it was made on.
        if pull.update(in: column) {
            editor.focus(.composer(column))
        }
    }

    func reportPhase(_ phase: ScrollPhase, in column: ColumnID) {
        pull.report(phase, in: column, blocked: drag.isActive)
    }

    func pinchChanged(_ magnification: CGFloat) {
        guard canZoom else { return }
        let wasTransitioning = zoom.isTransitioning
        zoom.pinchChanged(magnification)

        // The focused field is about to be swapped out for a ghost, so let the
        // keyboard leave with it.
        if !wasTransitioning, zoom.isTransitioning {
            editor.focus(nil)
        }
    }

    func pinchEnded(speed: CGFloat) {
        zoom.pinchEnded(speed: speed)
    }

    func toggleZoom() {
        guard canZoom else { return }
        editor.focus(nil)
        zoom.toggle()
    }

    /// A composer's draft becoming a row: the draft is spent, and the row is the
    /// data's business.
    ///
    /// Return on an empty composer is how you say you are finished. There is no
    /// row in it to add, and leaving the caret where it is would leave the
    /// keyboard up over a list with nothing being typed into it.
    func commit(_ title: String, in column: ColumnID) {
        editor.setDraft("", in: column)

        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            editor.focus(nil)
            return
        }
        data.add(title, to: column)
        editor.didCommit()
    }
}

// MARK: - Derived layout

/// Where every row sits in each of the two stacks it belongs to, measured from
/// the top of that stack's content. Rows wrap, so neither stack's geometry can
/// be arrived at by multiplying an index by a stride — both are running sums
/// over the heights the real rows reported.
///
/// Derived, not stored: built from the data and the measurements each time the
/// flying layer draws, so it cannot fall out of step with either.
///
/// The composer is the last row of both stacks, so its own height never feeds
/// into anyone else's offset and is never needed here.
private struct StackLayout {
    private(set) var globalY: [ItemID: CGFloat] = [:]
    /// Offset within the row's own page, plus which page that is.
    private(set) var listY: [ItemID: (page: Int, y: CGFloat)] = [:]
    private(set) var globalComposerY: CGFloat = 0
    private(set) var listComposerY: CGFloat = 0

    @MainActor
    init(data: TaskData, heights: [ItemID: CGFloat], page: Int) {
        var y: CGFloat = 0
        for item in data.items {
            globalY[item.uid] = y
            y += heights[item.uid] ?? 0
        }
        globalComposerY = y

        for (index, list) in data.lists.enumerated() {
            var y: CGFloat = 0
            for id in list.itemIDs {
                // A row can be in more than one list, and there is only one of
                // it to fly. It goes to the page being shown if that page holds
                // it, and otherwise to the first list that does — so the row
                // you are looking at always has a ghost, whichever other lists
                // it also belongs to.
                if listY[id] == nil || index == page {
                    listY[id] = (index, y)
                }
                y += heights[id] ?? 0
            }
            if index == page { listComposerY = y }
        }
    }
}

// MARK: - View: root

private extension View {
    /// Wholly here or wholly gone. Both real layers stay mounted the whole time
    /// — that is what lets either be scrolled behind the zoom and land already
    /// in place — so being off screen has to mean invisible, untappable, and
    /// unreadable at once. Any one of the three left out and a layer nobody can
    /// see is still swallowing taps or being read aloud.
    func onScreen(_ isOnScreen: Bool) -> some View {
        opacity(isOnScreen ? 1 : 0)
            .allowsHitTesting(isOnScreen)
            .accessibilityHidden(!isOnScreen)
    }
}

/// Every task in one list, or the same tasks split across the lists they belong
/// to — pinch to go between the two, and the rows fly from where they sat in one
/// to where they sit in the other.
///
/// The root holds the state and stacks the three layers over each other: the
/// global list, the lists, and the flying rows that carry one into the other.
/// Every decision in it belongs to a model; what is left here is composition.
struct TaskLists: View {
    @State private var model: TaskListsModel

    private let container: ModelContainer

    /// `inMemory` is for the preview, which should not be writing into the store
    /// the app is keeping.
    init(inMemory: Bool = false) {
        let container = inMemory ? TaskStorage.preview : TaskStorage.shared
        self.container = container
        _model = State(
            initialValue: TaskListsModel(context: container.mainContext)
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            ZStack(alignment: .topLeading) {
                // Exactly one of the three is up at a time, and a transition is
                // what puts the flying one there — so which layer is showing is
                // these two facts read directly, not a third one kept in step
                // with them.
                let flying = model.zoom.isTransitioning

                ColumnScene(column: .global, size: size)
                    .onScreen(!flying && !model.zoom.isOnLists)

                ListsRail(size: size)
                    .onScreen(!flying && model.zoom.isOnLists)

                // Mounted always, not only while it is flying. A view inserted
                // and moved in the same transaction has no previous frame to
                // animate from, so it would simply appear at its destination —
                // which a pinch hides, its first change mounting the layer and
                // later ones moving it, but a double tap does both at once.
                // Kept on screen it costs nothing: at either endpoint the
                // ghosts sit exactly on top of the rows they are ghosting.
                FlyingRows(size: size)
                    .opacity(flying ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                CarriedRow(size: size)
            }
            .coordinateSpace(.named(dragSpace))
            .contentShape(.rect)
            // Alongside the scroller rather than ahead of it. Priority only
            // decides who gets a touch first, and by the time a second finger
            // lands the first has long since gone to the list — so a pinch that
            // has to win the touch outright can only be started by two fingers
            // arriving at the same instant. Running alongside, it can begin
            // whatever the list is already doing, and stops it on the way in.
            //
            // Stood down while a row is being carried: it is two fingers, and it
            // would take the one meant for scrolling under the row.
            .simultaneousGesture(
                pinch,
                including: model.drag.isActive ? .none : .all
            )
        }
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                // Bars are presented rather than contained, and take the
                // environment of the view they are attached to rather than the
                // one inside it — so this is the one place the model is handed
                // over by hand.
                TitleLabel().environment(model)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: model.pull.request)
        .safeAreaBar(edge: .bottom) { bottomBar }
        // Everything below here reads the models rather than being handed their
        // values, so nothing has to thread state down through the two real lists
        // that don't use it.
        .environment(model)
        .modelContainer(container)
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { model.pinchChanged($0.magnification) }
            .onEnded { model.pinchEnded(speed: $0.velocity) }
    }

    /// The strip of lists, and the button that goes between the two sides of the
    /// zoom. Which list you are on is picked here now rather than by swiping the
    /// lists themselves: horizontal swipes on a row belong to the delete behind
    /// it, and a list that both pages and deletes on the same movement can only
    /// guess which was meant.
    private var bottomBar: some View {
        // The zoom's own 0…1, so the strip arrives and leaves on the pinch
        // rather than after it: blurred and undersized while the lists are still
        // on their way, sharp and full size by the time they land.
        let lists = model.zoom.progress
        let settled = model.zoom.isOnLists && !model.zoom.isTransitioning

        return HStack(spacing: 10) {
            ListTabStrip()
                .scaleEffect(0.86 + 0.14 * lists, anchor: .bottom)
                .blur(radius: 8 * (1 - lists))
                .opacity(lists)
                // The space it takes is kept whichever side of the zoom is
                // showing, so the button beside it doesn't shift as the lists
                // come and go.
                .allowsHitTesting(settled)
                .accessibilityHidden(!settled)

            Button {
                model.toggleZoom()
            } label: {
                Image(systemName: model.zoom.isOnLists
                    ? "rectangle.grid.1x2" : "square.stack")
                    .font(.title3)
                    .frame(width: 48, height: 48)
                    .glassEffect(
                        .regular.tint(Color(uiColor: .systemBackground)),
                        in: .circle
                    )
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                model.zoom.isOnLists ? "Show all items" : "Show lists"
            )
        }
        .frame(height: 48)
        .padding(.horizontal, 20)
        // The bar sits on the keyboard when there is one, and a bar resting
        // directly on that edge reads as stuck to it.
        .padding(.bottom, model.editor.focused == nil ? 0 : 8)
        .animation(
            .snappy(duration: 0.2),
            value: model.editor.focused == nil
        )
    }
}

/// The title: which list you are looking at, shrinking as that list scrolls.
private struct TitleLabel: View {
    @Environment(TaskListsModel.self) private var model

    /// Full size, and what it shrinks to once the list has scrolled — which it
    /// does over the first 52pt, so the collapse is done well before the first
    /// screenful is.
    private static let size: CGFloat = 28
    private static let collapsed: CGFloat = 17

    /// Derived here rather than stored anywhere: it is a formula over the scroll
    /// position, and nothing but this text depends on it.
    private var scale: CGFloat {
        let t = min(max(model.activeScrollY / 52, 0), 1)
        return (Self.size + (Self.collapsed - Self.size) * t) / Self.size
    }

    var body: some View {
        Text(model.title)
            .font(.system(size: Self.size, weight: .semibold))
            .contentTransition(.numericText())
            .lineLimit(1)
            .scaleEffect(scale)
            .animation(.easeInOut(duration: 0.25), value: model.title)
            .contentShape(.rect)
            .onTapGesture(count: 2) { model.toggleZoom() }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(
                model.zoom.isOnLists
                    ? "Double tap to show all items"
                    : "Double tap to show lists"
            )
    }
}

// MARK: - View: the tab strip

/// The lists as a strip of capsules, one at a time, its neighbours pressed in at
/// either side — scroll it to move between lists, which is the job the pager
/// used to do before horizontal movement on a row became the delete behind it.
///
/// Only ever touched from the lists' own side of the zoom: on the global list
/// there is nothing here to pick, and the bar fades it out — see
/// `TaskLists.bottomBar`.
///
/// The same control as `BottomTabsDemo`, with the lists in the tabs' place: a
/// paging scroller whose position, read as a fraction of a page, is which list
/// is being asked for.
private struct ListTabStrip: View {
    @Environment(TaskListsModel.self) private var model

    private static let padding: CGFloat = 4

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(model.data.lists.indices, id: \.self) { index in
                    ListTabItem(title: model.data.lists[index].title)
                }
            }
        }
        .frame(maxHeight: .infinity)
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            let width = geometry.containerSize.width
            guard width > 0 else { return 0 }
            return (geometry.contentOffset.x + geometry.contentInsets.leading)
                / width
        } action: { _, progress in
            model.slidePages(to: progress)
        }
        .padding(Self.padding)
        .glassEffect(.clear.tint(.primary.opacity(0.12)), in: .capsule)
        .contentShape(.interaction, Capsule())
    }
}

/// One list's capsule. It fills the strip when it is the one being shown and is
/// squeezed to a stub as it leaves, so the strip reads as one label with the
/// next one already pushing at it.
private struct ListTabItem: View {
    let title: String

    var body: some View {
        GeometryReader {
            let rect = $0.frame(in: .scrollView(axis: .horizontal))
            let metrics = TabTransitionMetrics(rect: rect)

            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .compositingGroup()
                .blur(radius: metrics.contentOpacity * 10)
                .opacity(1 - metrics.contentOpacity)
                .frame(width: metrics.width, height: rect.height)
                .glassEffect(
                    .regular.tint(Color(uiColor: .systemBackground)),
                    in: .capsule
                )
                .contentShape(.interaction, Capsule())
                .opacity(1 - metrics.containerOpacity)
                .offset(x: metrics.offset)
        }
        .containerRelativeFrame(.horizontal)
        .frame(maxHeight: .infinity)
    }
}

/// How much of a tab is showing, and what that does to it. All of it is a
/// formula over where the tab has got to in the strip, so the capsules answer
/// the scroll directly rather than being told what to do by a selection.
private struct TabTransitionMetrics {
    let width: CGFloat
    let contentOpacity: CGFloat
    let containerOpacity: CGFloat
    let offset: CGFloat

    init(rect: CGRect) {
        let rectWidth = max(rect.width, 1)
        let minX = rect.minX
        let visibleWidth = minX <= 0 ? rectWidth + minX : rectWidth - minX
        let progress = 1 - clampedToUnit(visibleWidth / rectWidth)
        let spacingCompression = -rectWidth / 4.5

        width = max(
            visibleWidth + (progress * spacingCompression),
            min(rectWidth, 60)
        )
        contentOpacity =
            minX < 0
            ? Self.fade(progress, after: 0.35)
            : 1 - Self.fade(abs(progress - 1), after: 0.5)
        containerOpacity = 1 - Self.fade(abs(progress - 1), after: 0.35)
        offset = minX <= 0 ? -minX : rectWidth - minX - width
    }

    private static func fade(_ value: CGFloat, after threshold: CGFloat) -> CGFloat {
        value > threshold ? clampedToUnit((value - threshold) / 0.1) : 0
    }
}

private func clampedToUnit(_ value: CGFloat) -> CGFloat {
    min(max(value, 0), 1)
}

// MARK: - View: scenes

/// One column in a scroller of its own, and the only scene in the file: the
/// global list is one of these, and so is every page of the rail. Both sides of
/// the zoom being the same view is what keeps them from drifting apart in what a
/// list is or how it behaves — the column it shows is the only difference.
///
/// A scroller per page rather than one shared scroller under the whole rail,
/// which is the difference between a composer the keyboard can reach and one it
/// can't: the keyboard makes room in the scroller the focused field is nearest
/// to, so every column's own field has to sit inside a scroller that can carry
/// it. The same arrangement hands the pull, the bounce and the edge effect to
/// the page they are being performed on.
private struct ColumnScene: View {
    let column: ColumnID
    let size: CGSize
    @Environment(TaskListsModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            scroller
                // A row typed into the composer lands above it and pushes it
                // down, towards the keyboard the composer is sitting on. So the
                // composer is put back: brought to the bottom edge of what can
                // be seen, which is where it was and where the next row will be
                // typed.
                //
                // Asked of the scroller by name rather than arranged for in the
                // geometry. The column keeps slack below its last row — a short
                // list has to be able to scroll far enough to collapse the title
                // — so the composer is never the bottom of the content, and no
                // anchoring of the content's end can speak for it.
                .onChange(of: model.editor.committed) {
                    guard model.editor.focused == .composer(column) else {
                        return
                    }
                    withAnimation(reorderAnimation) {
                        proxy.scrollTo(FieldID.composer(column), anchor: .bottom)
                    }
                }
        }
    }

    private var scroller: some View {
        ScrollView {
            ListColumn(column: column, size: size)
                .background(alignment: .top) {
                    ScrollProbe { model.scrollers.register($0, for: column) }
                        .frame(width: 0, height: 0)
                }
        }
        .scrollIndicators(.hidden)
        // Left live through a drag, so the other hand gets the real scroller —
        // its momentum, its bounce, all of it. The carrying finger is kept off
        // it by the list having been made to forget it.
        .scrollDisabled(
            model.zoom.isTransitioning || model.drag.mustLockScroll(in: column)
        )
        .scrollEdgeEffectStyle(.soft, for: .top)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .onScrollGeometryChange(for: Measurements.Pane.self) {
            Measurements.Pane(
                top: $0.contentOffset.y + $0.contentInsets.top,
                height: $0.containerSize.height - $0.contentInsets.top
                    - $0.contentInsets.bottom,
                overhang: $0.contentInsets.bottom
            )
        } action: { _, pane in
            model.reportScroll(pane, in: column)
        }
        // Whether a hand is on this list, which is half of what makes a pull —
        // the other half being where the list was when it arrived. Both come
        // from the scroller itself, so neither is being inferred from offsets
        // after the fact.
        //
        // Nothing here is fetched, so there is nothing to reload: the pull is
        // borrowed as a way to reach the composer without scrolling to the
        // bottom of the list to find it. `refreshable` would bring a spinner and
        // a refresh control's long throw with it, both of which promise a wait
        // that never comes.
        .onScrollPhaseChange { _, phase in
            model.reportPhase(phase, in: column)
        }
    }
}

/// The lists, side by side, one screen each — the same scene the global list
/// uses, laid out in a row that slides to the one being shown.
///
/// A plain offset rather than a horizontal scroller: nothing here is swiped any
/// more, since a horizontal movement on a row is the delete behind it. What
/// moves it is the strip in the bottom bar, and it is tied to the strip the
/// whole way rather than to where the strip ends up — the lists are the strip's
/// scroll position, drawn large.
///
/// Every page stays mounted, which is what keeps each list's own scroll position
/// across a trip to another one and back — and what lets the flying rows read a
/// page nobody is looking at.
private struct ListsRail: View {
    let size: CGSize
    @Environment(TaskListsModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(model.data.lists.indices, id: \.self) { index in
                ColumnScene(column: .list(index), size: size)
                    .frame(width: size.width)
            }
        }
        .frame(
            width: size.width * CGFloat(max(model.data.lists.count, 1)),
            alignment: .leading
        )
        // No animation of its own: the strip is already being flung, settled and
        // rubber-banded by a scroller, and every one of those is in the number
        // it reports. An animation here would be a second one, chasing the
        // first.
        .offset(x: -model.zoom.pageProgress * size.width)
        // The rail is wider than the screen; without this the pages either side
        // draw over the bars and out past the edges.
        .frame(width: size.width, alignment: .leading)
        .clipped()
    }
}

// MARK: - View: column

/// One list, top to bottom: its rows, then the composer that adds to it.
///
/// Rows sit edge to edge and flush against each other; the row's own border is
/// the only thing separating one from the next. This is the geometry
/// `StackLayout` walks, so the two have to agree: no spacing and no inset on
/// either side.
private struct ListColumn: View {
    let column: ColumnID
    let size: CGSize
    @Environment(TaskListsModel.self) private var model

    var body: some View {
        let items = model.data.rows(in: column)

        VStack(spacing: 0) {
            ForEach(items, id: \.uid) { item in
                // Emptied while a finger has it, leaving the slot the drop lands
                // in. The row up on the screen is drawn elsewhere, so hiding
                // this one takes nothing with it.
                EditableRow(item: item, width: size.width)
                    .opacity(model.drag.isCarrying(item.uid, in: column) ? 0 : 1)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height }
                        action: { model.measure.setHeight(item.uid, $0) }
            }

            ComposerRow(column: column)
                // Named, so the scroller can be asked for it by name when a row
                // lands above it — see `ColumnScene`.
                .id(FieldID.composer(column))
        }
        // The rows animate off the order itself rather than off whatever
        // transaction changed it, so a shuffle looks the same however it was
        // asked for.
        .animation(reorderAnimation, value: items)
        // A screenful, plus slack enough that even a short list can scroll far
        // enough to collapse the title.
        .frame(minHeight: size.height + 44, alignment: .top)
        // On the column, not on its rows. A row picked up here can end up in
        // another list — swiped there by the other hand — and leaves this
        // column's rows the moment it does. A recognizer living on that row
        // would go with it, mid-touch, and the drag would be cancelled out from
        // under the finger still holding it. The column outlives every row in
        // it, so the press it is holding outlives the move.
        .gesture(pickUp)
        .overlay(alignment: .top) { PullLabel(column: column) }
        // Where this column's first row sits on the screen the carried row is
        // drawn on. Measured, so it is right whatever a toolbar, a safe area or
        // a scroll edge effect does to the space in between, and it follows the
        // list as it scrolls.
        .onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .named(dragSpace)).minY
        } action: { model.measure.setOrigin($0, in: column) }
    }

    /// The whole of the column's part in a drag: which column it is, and where
    /// the finger is on the screen. Which row that lands on, and everything
    /// after, is worked out where the order lives.
    private var pickUp: PressDragGesture {
        PressDragGesture { touch in
            model.beginDrag(in: column, width: size.width, touch: touch)
        } onChanged: { touch in
            model.drag.changed(touch: touch)
        } onEnded: {
            model.drag.end()
        } onCarry: { touch, event in
            model.drag.ignoreForScrolling(touch, in: event)
        }
    }

}

/// What the pull grows instead of a spinner. It is the words themselves that
/// report the pull: out of focus and half size at the top of the list, full size
/// and sharp by the time the pull has been taken, so how far there is left to go
/// is legible without a separate thing to read it off.
///
/// Drawn in the column rather than over the scroller, so it rides down with the
/// rows, and hung in a zero-height box centred on the first row's top edge —
/// which puts it in the middle of the gap the pull is opening, at any depth,
/// without the label's own height having to be known.
private struct PullLabel: View {
    let column: ColumnID

    @Environment(TaskListsModel.self) private var model

    var body: some View {
        let progress = model.pull.progress(in: column)
        let taken = model.pull.hasFired(in: column)

        Text("New task")
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(taken ? .primary : .secondary)
            // Half size and out of focus at the top of the list, full size and
            // sharp once the pull is taken, so the pull is what brings the words
            // into being rather than revealing something already waiting.
            .scaleEffect(0.55 + 0.45 * progress)
            .blur(radius: 4 * (1 - progress))
            .opacity(progress)
            .animation(.snappy(duration: 0.2), value: taken)
            .offset(y: -model.pull.depth(in: column) / 2)
            .frame(height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - View: carried row

/// The row a finger has hold of, drawn on the screen rather than in the list it
/// came out of — which is what lets it stay under the finger while the list
/// scrolls underneath, and what lets it be seen over both layers at once. Its
/// slot in the list below is empty for as long as it is up here.
private struct CarriedRow: View {
    let size: CGSize

    @Environment(TaskListsModel.self) private var model

    var body: some View {
        if let carried = model.drag.carried,
           let item = model.data.item(carried.id) {
            TaskRow(
                title: item.title,
                seed: item.uid.hashValue,
                isLifted: carried.isLifted
            )
                .frame(width: size.width, alignment: .leading)
                // Drawn in a touch as it comes off the page and into the hand.
                .scaleEffect(carried.isLifted ? 0.92 : 1)
                .offset(x: model.drag.point.x, y: model.drag.point.y)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - View: flying layer

/// Every row, absolutely placed, lerped between its slot in the global stack and
/// its slot in the pager. Both stacks are built from the heights the real rows
/// reported, so the ghosts land exactly on top of them.
private struct FlyingRows: View {
    let size: CGSize

    @Environment(TaskListsModel.self) private var model

    var body: some View {
        // Rebuilt from the state each time rather than handed in: the heights
        // are the ones the real rows reported, which is what keeps a ghost
        // landing exactly on top of the row it is ghosting — the same number,
        // not one derived again.
        let stacks = StackLayout(
            data: model.data,
            heights: model.measure.heights,
            page: model.zoom.page
        )
        let p = model.zoom.progress
        let width = size.width

        ZStack(alignment: .topLeading) {
            ForEach(model.data.items, id: \.uid) { item in
                let from = globalPoint(stacks.globalY[item.uid] ?? 0)
                let slot = stacks.listY[item.uid]
                // No list to fly to, so it leaves down the bottom edge, keeping
                // its spacing on the way out rather than converging on a line.
                let to = slot.map { listPoint(page: $0.page, y: $0.y) }
                    ?? CGPoint(
                        x: from.x,
                        y: max(from.y + size.height, size.height)
                    )

                TaskRow(title: item.title, seed: item.uid.hashValue)
                    .frame(width: width)
                    .opacity(slot == nil ? 1 - p : 1)
                    .offset(lerp(from, to))
            }

            // One composer, carried from the global list's trailing slot to the
            // active page's. The other pages' composers are off screen anyway.
            // It swaps which draft it shows at the midpoint rather than
            // crossfading two of them, because both ends are empty in every case
            // but one: text typed into a list, left there, then zoomed away from.
            RowContent(dot: RowDot.composer) {
                composerGhost(
                    model.editor.draft(
                        in: p < 0.5 ? .global : .list(model.zoom.page)
                    )
                )
            }
            .rowSurface()
            .frame(width: width)
            .offset(
                lerp(
                    globalPoint(stacks.globalComposerY),
                    listPoint(page: model.zoom.page, y: stacks.listComposerY)
                )
            )
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// The composer's words as the transition flies them — a still, since the
    /// live field is off screen for the length of the flight and a second
    /// editable one in the air would be a second thing that could take the caret.
    ///
    /// Empty, it wears the field's own placeholder colour rather than SwiftUI's
    /// `.placeholder`, which draws a good deal darker than what a `TextField`
    /// puts on screen — this is standing in for that field, so the text must not
    /// visibly darken the moment a pinch takes the real one away.
    private func composerGhost(_ text: String) -> some View {
        Text(text.isEmpty ? ComposerRow.placeholder : text)
            .foregroundStyle(
                text.isEmpty
                    ? AnyShapeStyle(Color(uiColor: .placeholderText))
                    : AnyShapeStyle(.primary)
            )
    }

    private func lerp(_ a: CGPoint, _ b: CGPoint) -> CGSize {
        let p = model.zoom.progress
        return CGSize(
            width: a.x + (b.x - a.x) * p,
            height: a.y + (b.y - a.y) * p
        )
    }

    private func globalPoint(_ y: CGFloat) -> CGPoint {
        CGPoint(x: 0, y: y - model.measure.pane(.global).top)
    }

    private func listPoint(page: Int, y: CGFloat) -> CGPoint {
        CGPoint(
            x: CGFloat(page - model.zoom.page) * size.width,
            y: y - model.measure.pane(.list(model.zoom.page)).top
        )
    }
}

// MARK: - View: row contents

/// The two dots: a task's, and the one on a row that isn't a task yet.
private enum RowDot {
    static let task = "circle"
    static let composer = "circle.dashed"
}

/// What every row in the file is made of: a dot, and words beside it. The live
/// rows put a field in, the still ones a `Text`, and the layout that holds the
/// two together is written once — so a row and the ghost that flies in its place
/// cannot drift apart in spacing, weight, or where the dot sits.
private struct RowContent<Words: View>: View {
    let dot: String
    @ViewBuilder var words: Words

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: RowSurface.gap) {
            Image(systemName: dot)
                .font(.body)
                .foregroundStyle(.tertiary)

            words.font(.body.weight(.medium))
        }
    }
}

/// A row whose words can be typed into. One view for both kinds, because they
/// are the same row with different text behind them: a task's own title, which
/// writes through to the store, or a draft that is not a task yet.
private struct RowField: View {
    let dot: String
    let placeholder: String
    let field: FieldID
    let seed: Int
    @Binding var text: String
    /// What Return means for this row, and whether the caret stays for another
    /// one. The composer keeps it — that is what lets rows be typed back to
    /// back — and a row's own title lets it go.
    let onReturn: () -> Bool

    @Environment(TaskListsModel.self) private var model

    var body: some View {
        RowContent(dot: dot) {
            RowTextView(
                text: $text,
                placeholder: placeholder,
                // No `@FocusState` anywhere in the file: the caret has one owner,
                // the editor, and this is the binding that keeps the responder in
                // step with it — both ways, since a keyboard dismissed by hand
                // has to be able to say so.
                isFocused: Binding(
                    get: { model.editor.focused == field },
                    set: { model.editor.focus($0 ? field : nil) }
                ),
                onReturn: onReturn
            )
            // The words start at the top of the field's own frame, so the dot
            // hangs one ascent below that — the same guide a `Text` would work
            // out for itself.
            .alignmentGuide(.firstTextBaseline) { d in
                d[.top] + UIFont.row.ascender
            }
        }
        .rowSurface(seed: seed)
    }
}

/// The words of a row, in a text view of our own.
///
/// Here for one reason: Return. SwiftUI's field cannot answer it without first
/// inserting it — `onSubmit` never fires on a field that wraps — so the newline
/// lands in the text, the field lays itself out a line taller, and whatever
/// picks the newline back out is correcting something that has already happened.
/// An empty line under the words is what that looks like.
///
/// UIKit asks before it inserts. Return is answered and nothing is inserted, so
/// there is nothing to undo and no line to explain.
private struct RowTextView: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    @Binding var isFocused: Bool
    let onReturn: () -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(field: self)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        // Not a scroller: it grows to fit its words, so a row is as tall as its
        // title and no taller — the same height the still of it flies at.
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.returnKeyType = .done
        view.font = .row

        let label = UILabel()
        label.numberOfLines = 0
        label.font = .row
        label.textColor = .placeholderText
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: view.topAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            label.trailingAnchor.constraint(
                lessThanOrEqualTo: view.trailingAnchor
            ),
        ])
        context.coordinator.placeholder = label

        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.field = self

        if view.text != text { view.text = text }
        view.font = .row
        context.coordinator.placeholder?.font = .row
        context.coordinator.placeholder?.text = placeholder
        context.coordinator.placeholder?.isHidden = !text.isEmpty

        context.coordinator.matchResponder(of: view)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UITextView,
        context: Context
    ) -> CGSize? {
        uiView.sizeThatFits(
            CGSize(
                width: proposal.width ?? UIView.layoutFittingExpandedSize.width,
                height: .greatestFiniteMagnitude
            )
        )
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var field: RowTextView
        weak var placeholder: UILabel?

        init(field: RowTextView) {
            self.field = field
        }

        func textViewDidChange(_ view: UITextView) {
            field.text = view.text
            placeholder?.isHidden = !view.text.isEmpty
        }

        func textViewDidBeginEditing(_ view: UITextView) {
            field.isFocused = true
        }

        func textViewDidEndEditing(_ view: UITextView) {
            field.isFocused = false
        }

        /// Where Return is answered. Nothing is inserted either way: a Return
        /// typed is the row being finished, and text arriving with newlines in
        /// it — pasted — becomes the one line a row draws.
        func textView(
            _ view: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String
        ) -> Bool {
            guard text.contains(where: \.isNewline) else { return true }

            if text.count == 1 {
                if !field.onReturn() { view.resignFirstResponder() }
            } else {
                view.insertText(
                    text.split(whereSeparator: \.isNewline).joined(separator: " ")
                )
            }
            return false
        }

        /// The responder brought into line with the editor. Deferred on the way
        /// in, because becoming first responder inside a SwiftUI update is a
        /// change made while the change that caused it is still being applied.
        func matchResponder(of view: UITextView) {
            if field.isFocused {
                guard !view.isFirstResponder else { return }
                DispatchQueue.main.async { [weak self, weak view] in
                    guard let self, let view, field.isFocused else { return }
                    view.becomeFirstResponder()
                }
            } else if view.isFirstResponder {
                view.resignFirstResponder()
            }
        }
    }
}

private extension UIFont {
    /// The row's face. The rounded design is set once in SwiftUI, on the root
    /// view; UIKit draws outside that environment and inherits nothing, so the
    /// text views have to ask for it themselves.
    static var row: UIFont {
        let base = UIFont.preferredFont(forTextStyle: .body)
        let weighted = base.fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.medium]
        ])
        guard let descriptor = weighted.withDesign(.rounded) else {
            return .systemFont(ofSize: base.pointSize, weight: .medium)
        }
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }
}

/// The last row of every column: the field that adds to that column. It holds no
/// text of its own — the draft belongs to `EditorModel`, so it survives the field
/// being swapped out for a ghost mid-zoom.
private struct ComposerRow: View {
    let column: ColumnID
    @Environment(TaskListsModel.self) private var model

    var body: some View {
        RowField(
            dot: RowDot.composer,
            placeholder: ComposerRow.placeholder,
            field: .composer(column),
            seed: 0,
            text: Binding(
                get: { model.editor.draft(in: column) },
                set: { model.editor.setDraft($0, in: column) }
            )
        ) {
            // The caret stays for the next row, unless there was nothing to add
            // — a Return on an empty composer is how you say you are finished,
            // and the keyboard goes with it.
            let draft = model.editor.draft(in: column)
            model.commit(draft, in: column)
            return !draft.trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
        }
    }

    static let placeholder = "Add item"
}

// MARK: - View: rows

/// The one row surface — padding, fill, border, and everything the zoom does to
/// a row in flight. Tasks, composers, and the flying ghosts all wear it, so no
/// row can end up looking like a different kind of thing than the row above; it
/// says nothing about what is inside one.
///
/// A modifier rather than a wrapper view, so anything that needs to look like a
/// row just says so, without a container in between.
private struct RowSurface: ViewModifier {
    /// Fixes which way this row leans. Arbitrary between rows, but the same
    /// every frame for any one of them, so the lean is a property of the row
    /// rather than something that reshuffles as the drag moves.
    var seed = 0
    /// Set by the one row a finger is carrying, which is off the page for as
    /// long as it is held rather than for the length of a transition.
    var isLifted = false

    /// Rows have no height of their own: content plus this padding, and they
    /// wrap as far as the text needs. No clamp, because a row and the still of
    /// it that flies during a zoom have to come out the same height, and a field
    /// that has hit a line limit scrolls its own text where a `Text` ellipsises
    /// it — the same title at two different heights.
    private static let padV: CGFloat = 10
    private static let padH: CGFloat = 20
    /// Shared with the swipe action behind a row, which wears the same corner on
    /// the side it is uncovered from.
    static let radius: CGFloat = 16
    /// Widest a picked-up row leans, either way.
    private static let tiltDegrees: Double = 7
    /// Between a row's dot and its text. The one row metric anything outside
    /// this modifier needs, because the dot and the text are the row's contents
    /// and each kind of row assembles its own.
    static let gap: CGFloat = 8

    @Environment(TaskListsModel.self) private var model

    /// How far off the page a row is being carried, 0…1: zero at both endpoints
    /// and peaking mid-zoom, so a row visibly gets picked up as it leaves and is
    /// set back down as it lands. At rest this is zero, which is what makes it
    /// safe to read here rather than pass in — the real lists are only ever on
    /// screen at an endpoint, so only the flying rows can see a non-zero value.
    private var lift: CGFloat {
        let progress = model.zoom.progress
        let zoom = min(progress, 1 - progress) * 2
        return max(0, max(zoom, isLifted ? 1 : 0))
    }

    /// Rides the same curve as the border, so the row leans as it is picked up
    /// and is square again by the time it lands.
    private var tilt: Angle {
        let bias = Double(abs(seed % 1000)) / 500 - 1 // -1…1
        return .degrees(bias * Self.tiltDegrees * lift)
    }

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, Self.padV)
            .padding(.horizontal, Self.padH)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Untinted, so the row reads as bare text — but still an opaque
            // fill, because rows pass over each other in flight (the listless
            // ones slide down through the rest) and transparent rows would let
            // two sets of text overlap for the length of the zoom.
            .background(.background, in: .rect(cornerRadius: Self.radius))
            // Only while the row is off the page. At rest the rows sit flush
            // against each other, where an outline would draw a grid; in flight
            // it is what gives a picked-up row an edge to be seen against the
            // rows it is passing over.
            .overlay {
                RoundedRectangle(cornerRadius: Self.radius)
                    .stroke(.gray, lineWidth: 0.5)
                    .opacity(lift)
            }
            .shadow(
                color: .black.opacity(0.14 * lift),
                radius: 8 * lift,
                y: 3 * lift
            )
            .rotationEffect(tilt)
    }
}

private extension View {
    func rowSurface(seed: Int = 0, isLifted: Bool = false) -> some View {
        modifier(RowSurface(seed: seed, isLifted: isLifted))
    }
}

/// A task as something to look at: its dot and its title, no field and no
/// gestures. What the ghosts and the carried row wear, since neither is a row
/// anything can be typed into — there is one caret, and the row in the list has
/// it.
private struct TaskRow: View {
    let title: String
    /// The real row's, passed in rather than hashed from the title, so a ghost
    /// leans exactly the way the row it is standing in for does.
    let seed: Int
    var isLifted = false

    var body: some View {
        RowContent(dot: RowDot.task) { Text(title) }
            .rowSurface(seed: seed, isLifted: isLifted)
    }
}

/// A task as the list shows it: a field holding its own title, riding in a lane
/// that can be pushed aside to uncover the delete.
///
/// The title is not a draft of anything — the field writes straight through to
/// the row in the store, so there is no commit and nothing to lose by leaving.
private struct EditableRow: View {
    let item: TaskItem
    let width: CGFloat

    @Environment(TaskListsModel.self) private var model

    var body: some View {
        SwipeLane(width: width, isLocked: model.drag.isActive) {
            model.delete(item.uid)
        } content: {
            TaskField(item: item)
        }
    }
}

/// Swipe to delete, arbitrated by the framework rather than by us.
///
/// The row rides in a scroller of its own, with the delete laid out beside it. A
/// scroller that can only go across leaves a finger going down to the list it is
/// inside — that arbitration is UIKit's, it is the same one every horizontal
/// strip in a vertical list has always relied on, and it cannot be argued with
/// by a gesture of ours. Nothing here judges a direction, claims a touch, or
/// asks the list to disregard a finger. Which is the whole point: every one of
/// those judgements was a way for a scroll to go missing.
private struct SwipeLane<Content: View>: View {
    let width: CGFloat
    /// A row in hand is not a row being swiped; the finger is spoken for.
    let isLocked: Bool
    let onDelete: () -> Void
    @ViewBuilder var content: Content

    /// How far the lane has been pushed. View state because it is the framework's
    /// own — a scroll position, reported by the scroller that owns it.
    @State private var pushed: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                content.frame(width: width)

                DeleteAction(action: onDelete)
                    .frame(width: SwipeAction.width)
            }
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(isLocked)
        .scrollTargetBehavior(SwipeAction.Snap())
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: {
            _, x in pushed = x
        }
        // Carried past the action and let go of, which is the long swipe that
        // means it. Read on the release rather than as it passes, so a row is
        // never deleted out from under a finger still holding it.
        .onScrollPhaseChange { old, phase in
            guard old == .interacting, phase != .interacting else { return }
            if pushed > SwipeAction.commit { onDelete() }
        }
    }
}

/// What the lane rests at, and how far past it a swipe has to be carried to mean
/// the row is gone.
private enum SwipeAction {
    static let width: CGFloat = 96
    static let commit: CGFloat = width + 80

    /// Open or shut, whichever the release was heading for — so a flick opens
    /// the action without having to be carried the whole way across.
    struct Snap: ScrollTargetBehavior {
        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            target.rect.origin.x =
                target.rect.origin.x > SwipeAction.width / 2 ? SwipeAction.width : 0
        }
    }
}

/// The row's title, editable in place. Nothing but a `RowField` over the row's
/// own title: there is no draft and no commit, since the field writes straight
/// into the store.
private struct TaskField: View {
    let item: TaskItem
    var body: some View {
        @Bindable var item = item

        RowField(
            dot: RowDot.task,
            placeholder: "New task",
            field: .row(item.uid),
            // Hashed from the row's identity rather than its text: an arbitrary
            // lean per row, and one that holds still as the title is typed.
            seed: item.uid.hashValue,
            text: $item.title
        ) {
            // Return finishes the row rather than opening a second line in it,
            // and the caret goes with it. The title needs no committing: the
            // field has been writing it into the store all along.
            false
        }
    }
}

/// What a swipe uncovers: the trailing action every list on the system puts
/// there, sitting in the lane beside the row rather than behind it.
///
/// Rounded on the trailing side only, which is the row's own corner; the leading
/// side is a straight edge because the row is standing on it.
private struct DeleteAction: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "trash")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.red)
                .clipShape(
                    .rect(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: RowSurface.radius,
                        topTrailingRadius: RowSurface.radius
                    )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Delete")
    }
}

// MARK: - UIKit bridges

/// Finds the scroller it is planted in and hands it over, so the drag can ask
/// it for two touches while a row is up. SwiftUI offers no way to say that one
/// particular finger is spoken for, and a view of our own living in the content
/// is the one thing that knows what it is inside.
private struct ScrollProbe: UIViewRepresentable {
    let found: (UIScrollView) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = ProbeView()
        view.found = found
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}

    private final class ProbeView: UIView {
        var found: ((UIScrollView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }

            var view = superview
            while let current = view {
                if let scroller = current as? UIScrollView {
                    found?(scroller)
                    return
                }
                view = current.superview
            }
        }
    }
}

/// A press that turns into a drag without letting go. A UIKit recognizer rather
/// than a long press sequenced before a SwiftUI drag, because this is really a
/// question of arbitration with the scroll view: a finger that moves before the
/// press is held is a scroll and this never starts, and one that holds still
/// first takes the row and keeps it however far it travels after.
private struct PressDragGesture: UIGestureRecognizerRepresentable {
    /// Where the press came good, which is the one moment a row is chosen. Kept
    /// apart from `onChanged` because the choice is made once: a press that
    /// began on the composer picks up nothing, and must not pick something up
    /// later just because the finger wandered over a row on its way.
    var onBegan: (CGPoint) -> Void
    var onChanged: (CGPoint) -> Void
    var onEnded: () -> Void
    /// The touch this press is holding, so the list can be told to leave it out.
    var onCarry: (UITouch, UIEvent) -> Void

    /// Lets the scroller's pan keep running alongside this. Without it, this
    /// gesture beginning prevents that pan for the whole touch sequence, and a
    /// second finger arriving later finds it already out of the running.
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gesture: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    /// A recognizer of its own, for one reason: the touch it is holding has to
    /// be handed out along with the event that moved it. `ignore(_:for:)` wants
    /// both, and `touchesMoved` is the only place either is offered.
    final class Recognizer: UILongPressGestureRecognizer {
        var onCarry: ((UITouch, UIEvent) -> Void)?

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesMoved(touches, with: event)
            guard state == .began || state == .changed, let touch = touches.first
            else { return }
            onCarry?(touch, event)
        }
    }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let gesture = Recognizer()
        // Long enough that an ordinary flick is still a scroll, short enough that
        // a deliberate pick-up doesn't feel like waiting for permission.
        gesture.minimumPressDuration = 0.3
        gesture.numberOfTapsRequired = 0
        gesture.numberOfTouchesRequired = 1
        // It sits over the whole column now, composer included, so it has to
        // leave the touches it sees alone: a long press inside the text field is
        // the field's business — the caret, the magnifier — and this recognizing
        // over the top of it would take all of that away.
        gesture.cancelsTouchesInView = false
        gesture.delegate = context.coordinator
        gesture.onCarry = onCarry
        return gesture
    }

    func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {
        recognizer.onCarry = onCarry
    }

    func handleUIGestureRecognizerAction(
        _ recognizer: Recognizer,
        context: Context
    ) {
        // Converted onto the screen the carried row is drawn on, rather than
        // measured against the column it began in — that column scrolls, and
        // pages away entirely, while the finger stays where it is.
        let touch = context.converter.convert(
            globalPoint: recognizer.location(in: nil),
            to: .named(dragSpace)
        )

        switch recognizer.state {
        case .began: onBegan(touch)
        case .changed: onChanged(touch)
        default: onEnded()
        }
    }
}

#Preview {
    NavigationStack {
        TaskLists(inMemory: true)
            .fontDesign(.rounded)
    }
}
