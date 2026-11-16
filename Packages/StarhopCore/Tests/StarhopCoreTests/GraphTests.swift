import Foundation
import Testing
@testable import StarhopCore

/// A transition for the generated parity library (GraphParityData). `createdAt` is the web's number.
func parityLink(
    _ from: String, _ to: String, _ kind: TransitionKind, _ rating: Int, _ status: TransitionStatus,
    _ starred: Bool, _ createdAt: Int
) -> Transition {
    Transition(
        from: from, to: to, kind: kind, rating: Rating(rating), status: status, starred: starred,
        createdAt: Date(timeIntervalSince1970: Double(createdAt))
    )
}

/// graph.test.ts's library, built as its `L` helper does: rating 3 and a plain transition by default,
/// status tested, and createdAt counting up from 1.
private let webLinks: [Transition] = {
    var n = 0
    func L(_ from: String, _ to: String, _ rating: Int = 3, _ kind: TransitionKind = .transition) -> Transition {
        n += 1
        return Transition(from: from, to: to, kind: kind, rating: Rating(rating), status: .tested,
                          createdAt: Date(timeIntervalSince1970: Double(n)))
    }
    return [L("a", "b", 5), L("b", "c"), L("c", "d"), L("a", "x", 1), L("x", "d"), L("d", "e"), L("b", "d", 0),
            L("m", "n", 2, .mashup), L("e", "a")]
}()

private let webGraph = TransitionGraph(webLinks)

/// graph.test.ts, case for case.
@Suite("Graph: the web's cases")
struct GraphWebTests {
    @Test("Builds a look-ahead tree without cycles and counts hidden branches")
    func lookAheadTree() throws {
        let t = webGraph.buildTree(root: "a", direction: .outgoing, depth: 2, limits: [2, 1])
        #expect(t.children.map(\.songID) == ["b", "x"])
        let first = try #require(t.children.first)
        #expect(first.children.map(\.songID) == ["c"])
        #expect(first.hidden == 1)
        let deep = webGraph.buildTree(root: "a", direction: .outgoing, depth: 6, limits: [9])
        var visited = 0
        func walk(_ node: TransitionGraph.TreeNode, _ path: [String]) {
            #expect(!path.contains(node.songID))
            for child in node.children {
                walk(child, path + [node.songID])
            }
            visited += 1
        }
        walk(deep, [])
        #expect(visited > 1)
    }

    @Test("Look-back follows links into a song")
    func lookBack() {
        let t = webGraph.buildTree(root: "d", direction: .incoming, depth: 1, limits: [9])
        #expect(t.children.map(\.songID).sorted() == ["b", "c", "x"])
    }

    @Test("Treats mashups as both directions")
    func mashupsBothWays() {
        #expect(webGraph.outEdges("n").first?.to == "m")
    }

    @Test("Counts hops to a target")
    func hops() {
        let h = webGraph.hopsTo("d")
        #expect(h["a"] == 2)
        #expect(h["b"] == 1)
        #expect(h["m"] == nil)
    }

    @Test("Finds several best paths, preferring better transitions")
    func bestPaths() throws {
        let paths = webGraph.bestPaths(from: "a", to: "e", k: 4)
        #expect(paths.count == 3)
        #expect(paths.map { $0.nodes.joined() }.contains("abcde"))
        #expect(try #require(paths.first).nodes.count == 4)
        for path in paths {
            #expect(Set(path.nodes).count == path.nodes.count)
        }
    }

    @Test("Finds a long chain")
    func longChain() {
        #expect(webGraph.longestChain(from: "a").nodes.joined() == "abcde")
    }

    @Test("Splits components")
    func components() {
        #expect(webGraph.components().map(\.count) == [6, 2])
    }
}

/// The TypeScript's own outputs on a 30-transition pseudo-random library (GraphParityData) against the port.
@Suite("Graph: parity with the web's TypeScript")
struct GraphParityTests {
    let graph = TransitionGraph(GraphParityData.links)

    @Test("Nodes in insertion order, and every edge list in the web's sorted order")
    func edgeOrder() {
        #expect(graph.nodes == GraphParityData.edges.map(\.0))
        for (node, out, inn) in GraphParityData.edges {
            #expect(graph.outEdges(node).map(edgeText).joined(separator: " ") == out, "out of \(node)")
            #expect(graph.inEdges(node).map(edgeText).joined(separator: " ") == inn, "into \(node)")
        }
    }

    @Test("bestPaths matches for all 132 ordered pairs: the same paths, order and costs to the bit")
    func bestPaths() {
        #expect(GraphParityData.bestPaths.count == 132)
        var compared = 0
        for (from, to, expected) in GraphParityData.bestPaths {
            let paths = graph.bestPaths(from: from, to: to, k: 5)
            let expectedPaths = expected.isEmpty ? [] : expected.split(separator: " ").map(String.init)
            #expect(paths.count == expectedPaths.count, "\(from) to \(to)")
            for (path, text) in zip(paths, expectedPaths) {
                let parts = text.split(separator: "=").map(String.init)
                #expect(path.nodes.joined(separator: ">") == parts[0], "\(from) to \(to)")
                #expect(path.cost == jsNumber(parts[1]), "\(from) to \(to): \(path.cost) against \(parts[1])")
                compared += 1
            }
        }
        #expect(compared > 100)
    }

    @Test("hopsTo matches for every target")
    func hops() {
        for (target, expected) in GraphParityData.hops {
            let text = graph.hopsTo(target).map { "\($0.key):\($0.value)" }.sorted().joined(separator: " ")
            #expect(text == expected, "hops to \(target)")
        }
    }

    @Test("buildTree matches both ways at several depths and limits, hidden branches included")
    func trees() {
        for (root, direction, depth, limits, expected) in GraphParityData.trees {
            let tree = graph.buildTree(root: root, direction: direction, depth: depth, limits: limits)
            #expect(treeText(tree) == expected, "\(root) \(direction) \(depth) \(limits)")
        }
    }

    @Test("longestChain matches from every song, and with songs to avoid")
    func chains() {
        for (start, expected) in GraphParityData.chains {
            let chain = graph.longestChain(from: start, budget: .seconds(60))
            #expect("\(chain.nodes.joined(separator: ">"))=\(jsText(chain.cost))" == expected, "from \(start)")
        }
        let avoiding = graph.longestChain(from: "s0", budget: .seconds(60), avoid: ["s1", "s5"])
        #expect("\(avoiding.nodes.joined(separator: ">"))=\(jsText(avoiding.cost))" == GraphParityData.avoidChain)
    }

    @Test("components match, the order inside each group and between tied groups included")
    func components() {
        #expect(graph.components().map { $0.joined(separator: " ") } == GraphParityData.components)
    }

    @Test("The web test's graph gives the same three paths at the same costs")
    func webTestCosts() {
        let paths = webGraph.bestPaths(from: "a", to: "e", k: 4)
        #expect(paths.map { "\($0.nodes.joined(separator: ">"))=\(jsText($0.cost))" } == GraphParityData.webTestPaths)
        #expect(webGraph.components().map { $0.joined(separator: " ") } == GraphParityData.webTestComponents)
    }

    private func edgeText(_ edge: TransitionGraph.Edge) -> String {
        "\(edge.from)>\(edge.to)\(edge.reversed ? "r" : "")"
    }

    private func treeText(_ node: TransitionGraph.TreeNode) -> String {
        var text = node.songID
        if node.hidden > 0 {
            text += "[+\(node.hidden):\(node.hiddenIDs.joined(separator: ","))]"
        }
        if !node.children.isEmpty {
            text += "(" + node.children.map(treeText).joined(separator: ",") + ")"
        }
        return text
    }

    /// JavaScript's `String(number)` for the values here: integers without ".0", others as Swift prints them
    /// (both print the shortest text that reads back to the same Double).
    private func jsText(_ x: Double) -> String {
        x == x.rounded() && abs(x) < 1e15 ? String(Int(x)) : "\(x)"
    }
}

/// Behaviour the web leaves to JavaScript, made explicit, and what the native model adds.
@Suite("Graph: Swift semantics")
struct GraphSwiftTests {
    private func link(
        _ from: String, _ to: String, rating: Int = 3, starred: Bool = false, at createdAt: Double = 0,
        kind: TransitionKind = .transition, status: TransitionStatus = .tested
    ) -> Transition {
        Transition(from: from, to: to, kind: kind, rating: Rating(rating), status: status, starred: starred,
                   createdAt: Date(timeIntervalSince1970: createdAt))
    }

    @Test("Edges sort by rating, then starred, then oldest, then arrival, as a stable sort leaves them")
    func edgeOrder() {
        let graph = TransitionGraph([
            link("a", "tie2", at: 5),
            link("a", "old", at: 1),
            link("a", "starred", starred: true, at: 9),
            link("a", "best", rating: 5, at: 9),
            link("a", "tie3", at: 5),
            link("a", "worst", rating: 0, at: 0),
        ])
        #expect(graph.outEdges("a").map(\.to) == ["best", "starred", "old", "tie2", "tie3", "worst"])
        // Fed in reverse, only the full tie (tie2 and tie3) changes places: arrival order decides it.
        let reversed = TransitionGraph(graph.outEdges("a").map(\.transition).reversed())
        #expect(reversed.outEdges("a").map(\.to) == ["best", "starred", "old", "tie3", "tie2", "worst"])
        #expect(reversed.nodes == ["a", "worst", "tie3", "tie2", "old", "starred", "best"])
    }

    @Test("Self-links and tombstoned transitions stay off the map")
    func skips() {
        var deleted = link("a", "c")
        deleted.deletedAt = Date(timeIntervalSince1970: 10)
        let graph = TransitionGraph([link("a", "a"), deleted, link("a", "b")])
        #expect(graph.nodes == ["a", "b"])
        #expect(graph.outEdges("a").map(\.to) == ["b"])
        #expect(graph.bestPaths(from: "a", to: "c").isEmpty)
    }

    @Test("Tree keys name the path: direction, then each transition ID, r for a reversed mashup edge")
    func treeKeys() throws {
        let forward = link("a", "b")
        let mashup = link("c", "a", kind: .mashup)
        let graph = TransitionGraph([forward, mashup])
        let tree = graph.buildTree(root: "a", direction: .outgoing, depth: 1, limits: [9])
        #expect(tree.key == "out")
        #expect(tree.edge == nil)
        #expect(Set(tree.children.map(\.key)) == ["out/\(forward.id)", "out/\(mashup.id)r"])
        // Look-back skips the mashup: it's drawn once, on the way out.
        let back = graph.buildTree(root: "a", direction: .incoming, depth: 1, limits: [9])
        #expect(back.key == "in")
        #expect(back.children.isEmpty)
    }

    @Test("Limits: past the end the last one applies, with none the cap is 6, and expanded shows all")
    func limits() {
        let graph = TransitionGraph((0..<8).map { link("root", "s\($0)", at: Double($0)) } + [link("s0", "t0"), link("s0", "t1"), link("s0", "t2")])
        let noLimits = graph.buildTree(root: "root", direction: .outgoing, depth: 1, limits: [])
        #expect(noLimits.children.count == 6)
        #expect(noLimits.hidden == 2)
        #expect(noLimits.hiddenIDs == ["s6", "s7"])
        let lastCarries = graph.buildTree(root: "root", direction: .outgoing, depth: 2, limits: [1])
        #expect(lastCarries.children.map(\.songID) == ["s0"])
        #expect(lastCarries.children.first?.children.map(\.songID) == ["t0"])
        #expect(lastCarries.children.first?.hiddenIDs == ["t1", "t2"])
        let expanded = graph.buildTree(root: "root", direction: .outgoing, depth: 1, limits: [1], expanded: ["out"])
        #expect(expanded.children.count == 8)
        #expect(expanded.hidden == 0)
        let atDepth = graph.buildTree(root: "root", direction: .outgoing, depth: 0, limits: [9])
        #expect(atDepth.children.isEmpty)
        #expect(atDepth.hidden == 8)
    }

    @Test("bestPaths: none to itself or out of reach, and at least the shortest for any k, as on the web")
    func bestPathsEdges() {
        #expect(webGraph.bestPaths(from: "a", to: "a").isEmpty)
        #expect(webGraph.bestPaths(from: "a", to: "m").isEmpty)
        #expect(webGraph.bestPaths(from: "nobody", to: "a").isEmpty)
        #expect(webGraph.bestPaths(from: "a", to: "e", k: 1).count == 1)
        #expect(webGraph.bestPaths(from: "a", to: "e", k: 0).count == 1)
        #expect(webGraph.bestPaths(from: "a", to: "e", k: 50).count == 3)
    }

    @Test("Song IDs containing \">\" don't collide (the web's joined strings would merge these two paths)")
    func idsWithArrows() {
        let graph = TransitionGraph([link("s", "a>b"), link("a>b", "t"), link("s", "a"), link("a", "b"), link("b", "t")])
        let paths = graph.bestPaths(from: "s", to: "t", k: 5)
        #expect(paths.map(\.nodes) == [["s", "a>b", "t"], ["s", "a", "b", "t"]])
    }

    @Test("Edge cost: a hop, 0.08 per missing flame, 0.05 for an idea; heard isn't penalized")
    func edgeCost() {
        func cost(_ transition: Transition) -> Double {
            TransitionGraph.edgeCost(.init(transition: transition, from: transition.from, to: transition.to, reversed: false))
        }
        #expect(cost(link("a", "b", rating: 5)) == 1)
        #expect(cost(link("a", "b", rating: 0, status: .idea)) == 1 + 5 * 0.08 + 0.05)
        #expect(cost(link("a", "b", rating: 3, status: .heard)) == cost(link("a", "b", rating: 3, status: .played)))
        #expect(cost(link("a", "b", rating: 3, status: .idea)) > cost(link("a", "b", rating: 3, status: .tested)))
    }

    @Test("longestChain keeps the first of equal chains and avoids what it's told")
    func longestChainEdges() {
        let graph = TransitionGraph([link("a", "b", at: 1), link("a", "c", at: 2)])
        #expect(graph.longestChain(from: "a").nodes == ["a", "b"])
        #expect(graph.longestChain(from: "a", avoid: ["b"]).nodes == ["a", "c"])
        #expect(graph.longestChain(from: "a").cost == -13)
        #expect(graph.longestChain(from: "lonely").nodes == ["lonely"])
    }

    @Test("longestChain follows a 3,000-song chain on a 512 KB thread without overflowing its stack")
    func longChainOnBackgroundStack() async {
        // A background thread's stack on Apple platforms. One frame per song overflowed it after a few
        // hundred songs in a debug build and between 1,000 and 3,000 in release.
        let graph = TransitionGraph((0..<3000).map { link("s\($0)", "s\($0 + 1)") })
        let nodes = await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: graph.longestChain(from: "s0", budget: .seconds(60)).nodes)
            }
            thread.stackSize = 512 * 1024
            thread.start()
        }
        #expect(nodes.count == 3001)
        #expect(nodes.last == "s3000")
    }

    @Test("longestChain with no time at all is just the start, as on the web")
    func longestChainNoBudget() {
        let chain = webGraph.longestChain(from: "a", budget: .seconds(-1))
        #expect(chain.nodes == ["a"])
        #expect(chain.edges.isEmpty)
        #expect(chain.cost == 0)
    }

    @Test("Degree counts a mashup both ways")
    func degree() {
        #expect(webGraph.degree(of: "a") == .init(outgoing: 2, incoming: 1))
        #expect(webGraph.degree(of: "m") == .init(outgoing: 1, incoming: 1))
        #expect(webGraph.degree(of: "nobody") == .init(outgoing: 0, incoming: 0))
    }

    @Test("Tied components keep the order their first songs appeared in")
    func componentTies() {
        let graph = TransitionGraph([link("y1", "y2"), link("x1", "x2"), link("z1", "z2"), link("z2", "z3")])
        #expect(graph.components() == [["z1", "z2", "z3"], ["y1", "y2"], ["x1", "x2"]])
    }
}
