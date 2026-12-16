//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;
const Vec = std.ArrayList;
const StrMap = std.StringHashMap;
const print = std.debug.print;

const Coords = struct {
    x: isize,
    y: isize,

    pub fn add(self: Coords, other: Coords) Coords {
        return self.add_xy(other.x, other.y);
    }

    pub fn sub(self: Coords, other: Coords) Coords {
        return self.sub_xy(other.x, other.y);
    }

    pub fn add_xy(self: Coords, x: isize, y: isize) Coords {
        return .{ .x = self.x + x, .y = self.y + y };
    }

    pub fn sub_xy(self: Coords, x: isize, y: isize) Coords {
        return .{ .x = self.x - x, .y = self.y - y };
    }

    pub fn div(self: Coords, by: isize) Coords {
        return .{ .x = @divTrunc(self.x, by), .y = @divTrunc(self.y, by) };
    }

    pub fn mul(self: Coords, by: isize) Coords {
        return .{ .x = self.x * by, .y = self.y * by };
    }
};

const Relative = struct {
    to: []const u8,
    x: isize,
    y: isize,

    pub fn to_coords(self: Relative) Coords {
        return .{ .x = self.x, .y = self.y };
    }
};

fn try_resolve_row(row: Row, locations: *StrMap(Coords)) !?[]const u8 {
    switch (row.direction) {
        .relative => |rel| {
            return try_resolve_relative(row.location, rel, locations);
        },
        .between => |bet| {
            return try_resolve_between(row.location, bet, locations);
        },
        .absolute => |abs| {
            return try_resolve_absolute(row.location, abs, locations);
        },
    }
}
fn try_resolve_relative(loc: []const u8, rel: Relative, locations: *StrMap(Coords)) !?[]const u8 {
    const loc_pos_opt = locations.get(loc);
    const rel_pos_opt = locations.get(rel.to);
    const transform = rel.to_coords();
    if (std.mem.eql(u8, loc, rel.to) and !std.meta.eql(transform, .{ .x = 0, .y = 0 })) {
        return InputError.ContradictingPositions;
    } else if ((rel_pos_opt == null) == (loc_pos_opt == null)) {
        return null;
    }

    var ret_loc: []const u8 = undefined;
    var ret_pos: Coords = undefined;

    if (loc_pos_opt) |loc_pos| {
        ret_pos = loc_pos.sub(transform);
        ret_loc = rel.to;
    } else if (rel_pos_opt) |rel_pos| {
        ret_pos = rel_pos.add(transform);
        ret_loc = loc;
    }
    if (try locations.fetchPut(ret_loc, ret_pos)) |old| {
        if (!std.meta.eql(old.value, ret_pos)) {
            return InputError.ContradictingPositions;
        }
        return null;
    }
    return ret_loc;
}

fn try_resolve_between(loc: []const u8, bet: Between, locations: *StrMap(Coords)) !?[]const u8 {
    const loc_pos_opt = locations.get(loc);
    const a_pos_opt = locations.get(bet.a);
    const b_pos_opt = locations.get(bet.b);

    var ret_loc: []const u8 = undefined;
    var ret_pos: Coords = undefined;

    if (loc_pos_opt) |loc_pos| {
        if (a_pos_opt) |a_pos| {
            const delta = loc_pos.sub(a_pos);
            ret_pos = loc_pos.add(delta);
            ret_loc = bet.b;
        } else if (b_pos_opt) |b_pos| {
            const delta = loc_pos.sub(b_pos);
            ret_pos = loc_pos.add(delta);
            ret_loc = bet.a;
        } else return null;
    } else if (a_pos_opt) |a_pos| {
        if (b_pos_opt) |b_pos| {
            ret_pos = a_pos.add(b_pos).div(2);
            ret_loc = loc;
        } else return null;
    } else {
        return null;
    }

    if (try locations.fetchPut(ret_loc, ret_pos)) |old| {
        if (!std.meta.eql(old.value, ret_pos)) {
            return InputError.ContradictingPositions;
        }
        return null;
    }
    return ret_loc;
}

fn try_resolve_absolute(loc: []const u8, coords: Coords, locations: *StrMap(Coords)) !?[]const u8 {
    if (try locations.fetchPut(loc, coords)) |old| {
        if (!std.meta.eql(old.value, coords)) {
            return InputError.ContradictingPositions;
        }
        return null;
    }
    return loc;
}

const Between = struct {
    a: []const u8,
    b: []const u8,
};

const Direction = union(enum) {
    absolute: Coords,
    relative: Relative,
    between: Between,
};

const Row = struct {
    location: []const u8,
    direction: Direction,
};

const ParseError = error{
    NoLocation,
    MalformedInput,
    NoShovel,
};

const InputError = error{
    ContradictingPositions,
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
        const row = try parse_row(try alloc.dupe(u8, line));
        try lines.append(alloc, row);
    }
    return lines;
}

pub fn get_connections(dir: Direction) [2]?[]const u8 {
    return switch (dir) {
        .relative => |rel| .{ rel.to, null },
        .absolute => .{ null, null },
        .between => |bet| .{ bet.a, bet.b },
    };
}

pub fn part1_challenge(rows: []const Row, alloc: std.mem.Allocator) !Coords {
    // Each location has a single canonical location
    //  - Absolute locations immediately reveal a location's spot
    //  - Non-absolute locations provide information both ways
    //  - Traverse from leaves, discovering new nodes as all their requirmeents get satisfied
    var new_locations: Vec([]const u8) = .empty;
    defer new_locations.deinit(alloc);
    var locations: StrMap(Coords) = .init(alloc);
    defer locations.deinit();
    var connections: StrMap(Vec(usize)) = .init(alloc);
    defer {
        var it = connections.valueIterator();
        while (it.next()) |vec| vec.deinit(alloc);
        connections.deinit();
    }

    // Fill in leaf nodes (absolute locations) and their dependencies
    for (rows, 0..) |row, i| {
        if (try try_resolve_row(row, &locations)) |new_loc| {
            try new_locations.append(alloc, new_loc);
        } else {
            var conns: [3]?[]const u8 = .{ row.location, null, null };
            for (get_connections(row.direction), 1..) |conn_opt, j| {
                const conn = conn_opt orelse break;
                conns[j] = conn;
            }
            // Every location can be determined by this relationship
            for (conns) |conn_opt| {
                const conn = conn_opt orelse break;
                var entry = try connections.getOrPut(conn);
                if (!entry.found_existing) entry.value_ptr.* = .empty;
                try entry.value_ptr.append(alloc, i);
            }
        }
    }

    // Whenever new information is obtained a location, re-check operations
    // that reference it. May give enough information to deduce a new point.
    while (new_locations.pop()) |new| {
        const dependents = connections.getPtr(new) orelse continue;
        for (dependents.items) |i| {
            if (try try_resolve_row(rows[i], &locations)) |new_loc| {
                try new_locations.append(alloc, new_loc);
            }
        }
    }

    return locations.get("SHOVEL") orelse ParseError.NoShovel;
}

const expect = std.testing.expect;
const expectError = std.testing.expectError;
const talloc = std.testing.allocator;

test "resolve_relative" {
    var locations: StrMap(Coords) = .init(talloc);
    defer locations.deinit();
    try expect(null == try try_resolve_relative("NA", .{ .to = "A", .x = 0, .y = 0 }, &locations));
    {
        const err = try_resolve_relative("NA", .{ .to = "NA", .x = 1, .y = 0 }, &locations);
        try expectError(InputError.ContradictingPositions, err);
    }
    try locations.put("A", .{ .x = 5, .y = 5 });
    {
        const err = try_resolve_relative("A", .{ .to = "A", .x = 1, .y = 0 }, &locations);
        try expectError(InputError.ContradictingPositions, err);
    }
    const b_ret = (try try_resolve_relative("B", .{ .to = "A", .x = 1, .y = 0 }, &locations)).?;
    try expect(std.mem.eql(u8, "B", b_ret));
    const b_pos = locations.get("B").?;
    try expect(std.meta.eql(b_pos, .{ .x = 6, .y = 5 }));
}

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

test "coords parsing" {
    const inputs = [_][]const u8{ "0,0", "18679,16989", "+145,-39", "-136,+180" };
    const outputs = [_]Coords{
        .{ .x = 0, .y = 0 },
        .{ .x = 18679, .y = 16989 },
        .{ .x = 145, .y = -39 },
        .{ .x = -136, .y = 180 },
    };
    for (inputs, outputs) |input, output| {
        try std.testing.expectEqualDeep(output, try parse_coords(input));
    }

    try expectError(ParseError.MalformedInput, parse_coords("12"));
    for ([_][]const u8{ "", ",", "1,", ",1", "a,1", "1, 2", "1,2,3", "1,2\r" }) |input| {
        const res = parse_coords(input);
        if (input.len == 0) try expectError(ParseError.MalformedInput, res) else try expectError(error.InvalidCharacter, res);
    }
}

test "direction parsing" {
    const inputs = [_][]const u8{ "at -1,2", "between A and B", "+1,-2 from A" };
    const outputs = [_]Direction{
        .{ .absolute = .{ .x = -1, .y = 2 } },
        .{ .between = .{ .a = "A", .b = "B" } },
        .{ .relative = .{ .to = "A", .x = 1, .y = -2 } },
    };
    for (inputs, outputs) |input, output| {
        try std.testing.expectEqualDeep(output, try parse_direction(input));
    }

    for ([_][]const u8{ "", "at", "between A", "1,2", "near A" }) |input| {
        try expectError(ParseError.MalformedInput, parse_direction(input));
    }
}

test "input parsing" {
    const io = std.testing.io;
    var arena: std.heap.ArenaAllocator = .init(talloc);
    defer arena.deinit();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    // Longer than the read buffer in total to force refills
    const data =
        \\RGFVWG is between RRDWDR and QMF
        \\KP is +145,-39 from SWSQBG
        \\SVTQ is -136,+180 from THHKB
        \\RSGN is at 18679,16989
    ;
    try tmp.dir.writeFile(io, .{ .sub_path = "input.txt", .data = data });

    const rows = try parse_input(tmp.dir, "input.txt", io, arena.allocator());
    try expect(4 == rows.items.len);
    try std.testing.expectEqualDeep(Row{ .location = "RGFVWG", .direction = .{ .between = .{ .a = "RRDWDR", .b = "QMF" } } }, rows.items[0]);
    try std.testing.expectEqualDeep(Row{ .location = "RSGN", .direction = .{ .absolute = .{ .x = 18679, .y = 16989 } } }, rows.items[3]);

    try expectError(error.FileNotFound, parse_input(tmp.dir, "missing.txt", io, arena.allocator()));
}

test "resolve_relative reverse" {
    var locations: StrMap(Coords) = .init(talloc);
    defer locations.deinit();
    try locations.put("B", .{ .x = 6, .y = 5 });
    const ret = (try try_resolve_relative("B", .{ .to = "A", .x = 1, .y = -2 }, &locations)).?;
    try std.testing.expectEqualStrings("A", ret);
    try std.testing.expectEqualDeep(Coords{ .x = 5, .y = 7 }, locations.get("A").?);
}

test "resolve_absolute new location" {
    var locations: StrMap(Coords) = .init(talloc);
    defer locations.deinit();
    const ret = (try try_resolve_absolute("A", .{ .x = 1, .y = 2 }, &locations)).?;
    try std.testing.expectEqualStrings("A", ret);
    try std.testing.expectEqualDeep(Coords{ .x = 1, .y = 2 }, locations.get("A").?);
}

test "resolve_between not enough known" {
    var locations: StrMap(Coords) = .init(talloc);
    defer locations.deinit();
    try expect(null == try try_resolve_between("M", .{ .a = "A", .b = "B" }, &locations));
    try locations.put("A", .{ .x = 0, .y = 0 });
    try expect(null == try try_resolve_between("M", .{ .a = "A", .b = "B" }, &locations));
    try expect(1 == locations.count());
}

// Given any two of an endpoint pair and their midpoint, the third is determined
fn expect_between_resolves(missing: []const u8) !void {
    const names = [_][]const u8{ "A", "M", "B" };
    const coords = [_]Coords{ .{ .x = 2, .y = -4 }, .{ .x = 5, .y = 1 }, .{ .x = 8, .y = 6 } };
    var locations: StrMap(Coords) = .init(talloc);
    defer locations.deinit();
    var expected: Coords = undefined;
    for (names, coords) |name, pos| {
        if (std.mem.eql(u8, name, missing)) expected = pos else try locations.put(name, pos);
    }
    const ret = try try_resolve_between("M", .{ .a = "A", .b = "B" }, &locations);
    try std.testing.expectEqualStrings(missing, ret orelse return error.Unresolved);
    try std.testing.expectEqualDeep(expected, locations.get(missing).?);
}

test "resolve_between midpoint" {
    try expect_between_resolves("M");
}

test "resolve_between first endpoint" {
    try expect_between_resolves("A");
}

test "resolve_between second endpoint" {
    try expect_between_resolves("B");
}

test "resolve_row dispatch" {
    var locations: StrMap(Coords) = .init(talloc);
    defer locations.deinit();
    try locations.put("A", .{ .x = 5, .y = 5 });
    const row: Row = .{ .location = "B", .direction = .{ .relative = .{ .to = "A", .x = 1, .y = 0 } } };
    try std.testing.expectEqualStrings("B", (try try_resolve_row(row, &locations)).?);
    try std.testing.expectEqualDeep(Coords{ .x = 6, .y = 5 }, locations.get("B").?);
}
