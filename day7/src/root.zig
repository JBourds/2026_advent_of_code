//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;
const Vec = std.ArrayList;
const print = std.debug.print;

const Coords = struct {
    x: isize,
    y: isize,

    pub fn eql(self: Coords, other: Coords) bool {
        return self.x == other.x and self.y == other.y;
    }
};

const Relative = struct {
    to: []const u8,
    x: isize,
    y: isize,

    pub fn eql(self: Relative, other: Relative) bool {
        return self.x == other.x and self.y == other.y and std.mem.eql(u8, self.to, other.to);
    }
};

const Between = struct {
    a: []const u8,
    b: []const u8,

    pub fn eql(self: Between, other: Between) bool {
        return std.mem.eql(u8, self.a, other.a) and std.mem.eql(u8, self.b, other.b);
    }
};

const Direction = union(enum) {
    absolute: Coords,
    relative: Relative,
    between: Between,

    pub fn eql(self: Direction, other: Direction) bool {
        if (std.meta.activeTag(self) != std.meta.activeTag(other)) return false;
        return switch (self) {
            inline else => |value, tag| value.eql(@field(other, @tagName(tag))),
        };
    }
};

const Row = struct {
    location: []const u8,
    direction: Direction,

    pub fn eql(self: Row, other: Row) bool {
        return std.mem.eql(u8, self.location, other.location) and self.direction.eql(other.direction);
    }
};

const ParseError = error{
    NoLocation,
    MalformedInput,
};

fn parse_coords(src: []const u8) !Coords {
    const x, const y = std.mem.cut(u8, src, ",") orelse return ParseError.MalformedInput;
    return .{ .x = try std.fmt.parseInt(isize, x, 10), .y = try std.fmt.parseInt(isize, y, 10) };
}

fn parse_direction(src: []const u8) !Direction {
    if (std.mem.cutPrefix(u8, src, "at ")) |coords| return .{ .absolute = try parse_coords(coords) };
    if (std.mem.cutPrefix(u8, src, "between ")) |names| {
        const a, const b = std.mem.cut(u8, names, " and ") orelse return ParseError.MalformedInput;
        return .{ .between = .{ .a = a, .b = b } };
    }
    const offset, const to = std.mem.cut(u8, src, " from ") orelse return ParseError.MalformedInput;
    const c = try parse_coords(offset);
    return .{ .relative = .{ .to = to, .x = c.x, .y = c.y } };
}

pub fn parse_row(line: []const u8) !Row {
    const location, const rest = std.mem.cut(u8, line, " is ") orelse return ParseError.MalformedInput;
    return .{ .location = location, .direction = try parse_direction(rest) };
}

// Parse input file into a topological ordering which
// ensures all requirements relevent to the shovel are known
// by the time the final instruction is obtained.
pub fn parse_input(dir: Io.Dir, path: []const u8, io: Io, alloc: std.mem.Allocator) !Vec(Row) {
    var lines: Vec(Row) = .empty;
    errdefer lines.deinit(alloc);
    const file = try Io.Dir.openFile(dir, io, path, .{ .mode = .read_only });
    var buf: [100]u8 = undefined;
    var reader = file.reader(io, &buf);
    while (try reader.interface.takeDelimiter('\n')) |line| {
        const row = try parse_row(line);
        try lines.append(alloc, row);
    }
    return lines;
}

pub fn part1_challenge(alloc: std.mem.Allocator) Coords {
    _ = alloc;
}

const expect = std.testing.expect;

test "row parsing" {
    const inputs = [_][]const u8{
        "RGFVWG is between RRDWDR and QMF",
        "KP is +145,-39 from SWSQBG",
        "SVTQ is -136,+180 from THHKB",
        "RSGN is at 18679,16989",
    };
    const outputs = [_]Row{
        .{
            .location = "RGFVWG",
            .direction = .{ .between = .{ .a = "RRDWDR", .b = "QMF" } },
        },
        .{ .location = "KP", .direction = .{ .relative = .{ .to = "SWSQBG", .x = 145, .y = -39 } } },
        .{ .location = "SVTQ", .direction = .{ .relative = .{ .to = "THHKB", .x = -136, .y = 180 } } },
        .{ .location = "RSGN", .direction = .{ .absolute = .{ .x = 18679, .y = 16989 } } },
    };
    for (inputs, outputs) |input, output| {
        const res = try parse_row(input);
        try std.testing.expectEqualDeep(output, res);
    }
}
