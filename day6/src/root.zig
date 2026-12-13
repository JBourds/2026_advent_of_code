//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;
const Map = std.AutoHashMap;
const Vec = std.ArrayList;

const ConnectionError = error{
    TooManyNeighbors,
    InvalidRow,
    InvalidNeighbor,
    NoMiddleLight,
};

const Connections = struct {
    neighbors: [4]?usize,

    pub fn init() Connections {
        return .{ .neighbors = @splat(null) };
    }

    pub fn add_neighbor(self: *Connections, num: usize) !void {
        for (self.neighbors, 0..) |neighbor, i| {
            // Allow connections to be overspecified
            if (neighbor == null or neighbor == num) {
                self.neighbors[i] = num;
                return;
            }
        }
        return ConnectionError.TooManyNeighbors;
    }

    pub fn num_neighbors(self: *Connections) usize {
        for (self.neighbors, 0..) |neighbor, i| {
            if (neighbor == null) return i;
        }
        return self.neighbors.len;
    }
};

const Row = struct {
    light: usize,
    conns: Connections,
};

pub fn read_until(haystack: []const u8, needle: []const u8, offset: *usize) bool {
    var i = offset.*;
    while (i < haystack.len and !std.mem.eql(u8, haystack[i .. i + needle.len], needle)) {
        i += 1;
    }
    if (i >= haystack.len) return false;
    offset.* = i;
    return true;
}

pub fn parse_row(row: []u8) !Row {
    var i: usize = 0;
    if (!read_until(row, "-", &i)) return ConnectionError.InvalidRow;
    const light = try std.fmt.parseInt(usize, row[0..i], 10);
    var conns: Connections = .init();
    i += 1;
    var start: usize = i;
    var end: usize = i;
    while (read_until(row, ",", &end)) {
        const neighbor = try std.fmt.parseInt(usize, row[start..end], 10);
        try conns.add_neighbor(neighbor);
        start = end + 1;
        end = start;
    }
    // End of row
    const neighbor = try std.fmt.parseInt(usize, row[start..], 10);
    try conns.add_neighbor(neighbor);
    return Row{ .light = light, .conns = conns };
}

pub fn parse_input(dir: Io.Dir, path: []const u8, io: Io, alloc: std.mem.Allocator) !Map(usize, Connections) {
    var connections: Map(usize, Connections) = .init(alloc);
    errdefer connections.deinit();

    const file = try Io.Dir.openFile(dir, io, path, .{ .mode = .read_only });
    var buf: [100]u8 = undefined;
    var reader = file.reader(io, &buf);
    while (try reader.interface.takeDelimiter('\n')) |line| {
        const row = try parse_row(line);
        try update_connections(&row, &connections);
    }
    return connections;
}

pub fn update_connections(row: *const Row, conns: *Map(usize, Connections)) !void {
    const light_res = try conns.getOrPut(row.light);
    if (!light_res.found_existing) light_res.value_ptr.* = Connections.init();
    // Add all neighbors up front so we don't worry about invalidated pointers
    for (row.conns.neighbors) |opt| {
        // Add the neighbor
        const neighbor = opt orelse break;
        const neighbor_res = try conns.getOrPut(neighbor);
        if (!neighbor_res.found_existing) neighbor_res.value_ptr.* = Connections.init();
        const light = conns.getPtr(row.light).?;
        try light.add_neighbor(neighbor);
        try neighbor_res.value_ptr.add_neighbor(row.light);
    }
}

pub fn distance_from_corners(light: usize, memos: *[3]Map(usize, usize)) ?[3]usize {
    const c1 = memos[0].get(light) orelse return null;
    const c2 = memos[1].get(light) orelse return null;
    const c3 = memos[2].get(light) orelse return null;
    return .{ c1, c2, c3 };
}

pub fn part1_challenge(conns: *const Map(usize, Connections), alloc: std.mem.Allocator) !usize {
    var memos: [3]Map(usize, usize) = @splat(.init(alloc));
    defer for (&memos) |*memo| memo.deinit();
    var key_iter = conns.keyIterator();

    // Triangulate, need three corners
    // The entry equidistant to all of them is center
    var it = conns.iterator();
    var corner_number: u8 = 0;
    while (it.next()) |entry| {
        if (entry.value_ptr.num_neighbors() == 2) {
            const memo = &memos[corner_number];
            try memo.put(entry.key_ptr.*, 0);
            try part1_mark_distances(entry.key_ptr.*, 1, conns, memo);
            corner_number += 1;
            if (corner_number == 3) break;
        }
    }

    // Part 1 Answer: Find one point with the same distance
    key_iter = conns.keyIterator();
    while (key_iter.next()) |k| {
        const c1, const c2, const c3 = distance_from_corners(k.*, &memos) orelse continue;
        if (c1 == c2 and c2 == c3) {
            std.debug.print("{d}: ({d}, {d}, {d})\n", .{ k.*, c1, c2, c3 });
            return k.*;
        }
    }

    return ConnectionError.NoMiddleLight;
}

pub fn get_grid_dim(n: usize) usize {
    return @as(usize, @intFromFloat(@sqrt(@as(f64, @floatFromInt(n)))));
}

pub fn part1_mark_distances(light: usize, n: usize, conns: *const Map(usize, Connections), memo: *Map(usize, usize)) !void {
    // Only need to travel N - 1 from a corner to find middle light
    const max_distance: usize = get_grid_dim(conns.count());
    if (n >= max_distance) return;

    const entry = conns.getPtr(light) orelse return ConnectionError.InvalidNeighbor;
    for (entry.neighbors) |opt| {
        const neighbor = opt orelse continue;
        const light_memo = memo.get(light) orelse return ConnectionError.InvalidNeighbor;
        const existing_solution = memo.get(neighbor) orelse max_distance;
        const candidate_solution = light_memo + 1;
        if (candidate_solution < existing_solution) {
            try memo.put(neighbor, candidate_solution);
            try part1_mark_distances(neighbor, n + 1, conns, memo);
        }
    }
}

test "update connection works" {
    const rows = [_]Row{
        .{ .light = 438, .conns = .{ .neighbors = .{ 1067, null, null, null } } },
        .{ .light = 450, .conns = .{ .neighbors = .{ 113, null, null, null } } },
        .{ .light = 126, .conns = .{ .neighbors = .{ 1137, 1173, 435, 1649 } } },
    };
    var connections: Map(usize, Connections) = .init(std.testing.allocator);
    defer connections.deinit();
    for (rows) |row| {
        try update_connections(&row, &connections);
    }
    for (rows) |row| {
        const e = connections.getEntry(row.light) orelse break;
        std.debug.print("{d} -> {any}\n", .{ e.key_ptr.*, e.value_ptr.* });
    }
}
