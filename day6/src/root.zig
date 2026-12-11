//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;
const Map = std.AutoHashMap;

const ConnectionError = error{
    TooManyNeighbors,
    InvalidRow,
};

const Connections = struct {
    neighbors: [4]?usize,

    pub fn init() Connections {
        return .{ .neighbors = @splat(null) };
    }

    pub fn add_neighbor(self: *Connections, num: usize) !void {
        for (self.neighbors, 0..) |neighbor, i| {
            if (neighbor == null) {
                self.neighbors[i] = num;
                return;
            }
        }
        return ConnectionError.TooManyNeighbors;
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

pub fn parse_input(dir: Io.Dir, path: []const u8, io: Io, alloc: std.mem.Allocator) !Map(usize, usize) {
    var connections: Map(usize, usize) = .init(alloc);
    defer connections.deinit();
    const file = try Io.Dir.openFile(dir, io, path, .{ .mode = .read_only });
    var buf: [100]u8 = undefined;
    var reader = file.reader(io, &buf);
    while (try reader.interface.takeDelimiter('\n')) |line| {
        const row = try parse_row(line);
        std.debug.print("{any}\n", .{row});
    }
    return connections;
}
