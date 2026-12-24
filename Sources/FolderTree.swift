import Foundation

/// An item that can be filed under a "/"-separated folder path
protocol FolderItem: Identifiable {
    var id: UUID { get }
    var folder: String? { get set }
}

struct FolderNode: Identifiable, Equatable {
    var id: String { fullPath }
    let name: String
    let fullPath: String
    var subfolders: [FolderNode]
    
    /// Paths of this folder and everything below it
    var allPaths: [String] { [fullPath] + subfolders.flatMap(\.allPaths) }
    
    func itemCount<Item: FolderItem>(in items: [Item]) -> Int {
        items.filter { $0.folder == fullPath }.count + subfolders.reduce(0) { $0 + $1.itemCount(in: items) }
    }
}

/// Folder operations shared by custom commands and quick notes
enum FolderTree {
    
    /// Builds the tree from item paths, adding missing parents. Siblings follow `order`, then the alphabet.
    static func build<Item: FolderItem>(from items: [Item], order: [String]) -> [FolderNode] {
        var paths = Set<String>()
        for folder in Set(items.compactMap(\.folder)) {
            var path = ""
            for part in folder.split(separator: "/") {
                path = path.isEmpty ? String(part) : "\(path)/\(part)"
                paths.insert(path)
            }
        }
        let children = Dictionary(grouping: paths, by: parent(of:))
        
        func nodes(under parent: String) -> [FolderNode] {
            let siblings = children[parent] ?? []
            let ordered = order.filter(siblings.contains)
            return (ordered + siblings.filter { !ordered.contains($0) }.sorted()).map {
                FolderNode(name: name(of: $0), fullPath: $0, subfolders: nodes(under: $0))
            }
        }
        return nodes(under: "")
    }
    
    /// Flattens the tree into indented labels for menus
    static func menuEntries(_ nodes: [FolderNode], depth: Int = 0) -> [(path: String, label: String)] {
        nodes.flatMap { node in
            [(path: node.fullPath, label: String(repeating: "   ", count: depth) + (depth == 0 ? "" : "└── ") + node.name)]
                + menuEntries(node.subfolders, depth: depth + 1)
        }
    }
    
    /// Swaps a folder with the sibling `offset` places away
    static func move<Item: FolderItem>(_ path: String, by offset: Int, items: [Item], order: inout [String]) {
        var siblings = siblingPaths(of: path, in: build(from: items, order: order))
        guard let index = siblings.firstIndex(of: path), siblings.indices.contains(index + offset) else { return }
        siblings.swapAt(index, index + offset)
        order = order.filter { !siblings.contains($0) } + siblings
    }
    
    /// Removes a folder, deleting its items or moving them out of it
    static func delete<Item: FolderItem>(_ path: String, deleteContents: Bool, items: inout [Item], order: inout [String]) {
        if deleteContents {
            items.removeAll { contains($0.folder, in: path) }
        } else {
            for index in items.indices where contains(items[index].folder, in: path) {
                let remaining = items[index].folder?.dropFirst(path.count + 1) ?? ""
                items[index].folder = remaining.isEmpty ? nil : String(remaining)
            }
        }
        order.removeAll { contains($0, in: path) }
    }
    
    /// Moves a folder and its contents into another folder ("" is the top level)
    static func nest<Item: FolderItem>(_ path: String, into newParent: String, items: inout [Item], order: inout [String]) {
        guard !contains(newParent, in: path) else { return }
        let newPath = newParent.isEmpty ? name(of: path) : "\(newParent)/\(name(of: path))"
        guard newPath != path else { return }
        
        for index in items.indices where contains(items[index].folder, in: path) {
            items[index].folder = newPath + (items[index].folder ?? "").dropFirst(path.count)
        }
        for entry in order where contains(entry, in: path) {
            order.removeAll { $0 == entry }
            let moved = newPath + entry.dropFirst(path.count)
            if !order.contains(moved) { order.append(moved) }
        }
        if !order.contains(newPath) { order.append(newPath) }
    }
    
    /// Swaps an item with its neighbour in the same folder
    static func moveItem<Item: FolderItem>(id: UUID, by offset: Int, in items: inout [Item]) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let group = items.indices.filter { items[$0].folder == items[index].folder }
        guard let position = group.firstIndex(of: index), group.indices.contains(position + offset) else { return }
        items.swapAt(index, group[position + offset])
    }
    
    /// Path of the enclosing folder, or "" for a top-level folder
    static func parent(of path: String) -> String {
        path.split(separator: "/").dropLast().joined(separator: "/")
    }
    
    /// Trims a typed folder or tag name; blank becomes nil
    static func clean(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
    
    private static func name(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? ""
    }
    
    private static func contains(_ folder: String?, in path: String) -> Bool {
        guard let folder else { return false }
        return folder == path || folder.hasPrefix(path + "/")
    }
    
    private static func siblingPaths(of path: String, in tree: [FolderNode]) -> [String] {
        if tree.contains(where: { $0.fullPath == path }) { return tree.map(\.fullPath) }
        return tree.lazy.map { siblingPaths(of: path, in: $0.subfolders) }.first { !$0.isEmpty } ?? []
    }
}
