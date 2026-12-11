const std = @import("std");
const Io = std.Io;
const Vec = std.ArrayList;
const Map = std.AutoHashMap;

const CacheEntry = struct {
    remaining: usize,
    value: usize,
};

const Op = union(enum) {
    append: u8,
    multiply: u8,
    divide: u8,
    replace: struct { target: u8, to: u8 },
    oct,
    bksp,

    fn eql(a: Op, b: Op) bool {
        return switch (a) {
            .append => |app| b == .append and app == b.append,
            .multiply => |app| b == .multiply and app == b.multiply,
            .divide => |app| b == .divide and app == b.divide,
            .replace => |rep| b == .replace and rep.target == b.replace.target and rep.to == b.replace.to,
            .oct => b == .oct,
            .bksp => b == .bksp,
        };
    }
};

pub fn sum_possibilities(ops: []const Op, max_ops: ?usize, max_num: ?usize, alloc: std.mem.Allocator) !usize {
    var found: Map(usize, void) = .init(alloc);
    defer found.deinit();
    var cache: Map(CacheEntry, void) = .init(alloc);
    defer cache.deinit();
    try find_possibilities(&found, &cache, ops, 0, max_ops, max_num);
    var sum: usize = 0;
    var it = found.keyIterator();
    while (it.next()) |num| {
        sum += num.*;
    }
    return sum;
}

pub fn perform_op(input: usize, op: Op) usize {
    return switch (op) {
        .append => |d| input * 10 + d,
        .multiply => |d| input * d,
        .divide => |d| input / d,
        .replace => |rep| replace_digits(input, rep.target, rep.to),
        .oct => base_10_to_octal(input),
        .bksp => input / 10,
    };
}

pub fn find_possibilities(found: *Map(usize, void), cache: *Map(CacheEntry, void), ops: []const Op, current: usize, remaining: ?usize, max_num: ?usize) !void {
    if (remaining) |r| {
        if (r == 0) return;
    }
    for (ops) |op| {
        const r = perform_op(current, op);
        if (r >= (max_num orelse std.math.maxInt(usize))) {
            continue;
        }
        const rem = remaining orelse 0;
        // Already have precomputed results from this, skip duplicated work
        if (try cache.fetchPut(.{ .remaining = rem, .value = r }, {})) |_| {
            continue;
        }
        try found.put(r, {});
        try find_possibilities(found, cache, ops, r, if (rem == 0) null else rem - 1, max_num);
    }
}

pub fn replace_digits(num: usize, target: u8, to: u8) usize {
    // Base Case: Last digit
    if (num < 10) {
        return if (num == target) to else num;
    }
    const digit = num % 10;
    if (digit == target) {
        return to + 10 * replace_digits(num / 10, target, to);
    } else {
        return digit + 10 * replace_digits(num / 10, target, to);
    }
}

pub fn base_10_to_octal(num: usize) usize {
    var sum: usize = 0;
    const mask: usize = 0b111;
    var i: usize = 1;
    var acc = num;
    while (acc > 0) {
        sum += i * (acc & mask);
        acc >>= 3;
        i *= 10;
    }
    return sum;
}

fn parse_digit(s: []const u8) ?u8 {
    if (s.len == 0) return null;
    var i: usize = 0;
    while (i < s.len and std.ascii.isDigit(s[i])) {
        i += 1;
    }
    return std.fmt.parseInt(u8, s[0..i], 10) catch null;
}

fn read_until(s: []const u8, offset: *usize, c: u8) bool {
    var i: usize = 0;
    while (i < s.len and s[i] != c) {
        i += 1;
    }
    if (s[i] == c) {
        offset.* += i;
        return true;
    }
    return false;
}

fn starts_with(haystack: []const u8, needle: []const u8) bool {
    if (haystack.len < needle.len or !std.mem.eql(u8, haystack[0..needle.len], needle)) {
        return false;
    }
    return true;
}

fn parse_op(s: []const u8) ?struct { usize, Op } {
    var i: usize = 0;
    while (i < s.len and s[i] != '[') {
        i += 1;
    }
    if (i >= s.len) {
        return null;
    }
    i += 1;

    // Lazy: Assuming well-formed input
    switch (s[i]) {
        // multiplication or division
        '*', '/' => {
            if (s.len < 3) {
                return null;
            }
            var op: Op = undefined;
            if (parse_digit(s[i + 1 ..])) |num| {
                if (s[i] == '*') {
                    op = Op{ .multiply = num };
                } else {
                    op = Op{ .divide = num };
                }
            }
            if (s.len < i + 2 or s[i + 2] != ']') {
                return null;
            }
            return .{ i + 3, op };
        },
        // oct
        'o' => {
            if (starts_with(s[i..], "oct]")) {
                return .{ i + 4, .oct };
            }
            return null;
        },
        // bksp
        'b' => {
            if (starts_with(s[i..], "bksp]")) {
                return .{ i + 5, .bksp };
            }
            return null;
        },
        else => {
            if (s.len < i + 5) {
                return null;
            }
            // [A] case
            var d1: u8 = undefined;
            if (parse_digit(s[i..])) |d| {
                d1 = d;
            }
            if (starts_with(s[i + 1 ..], "]")) {
                return .{ i + 2, Op{ .append = d1 } };
            }
            // [A->B] case
            var d2: u8 = undefined;
            if (!starts_with(s[i + 1 ..], "->")) {
                return null;
            }
            if (parse_digit(s[i + 3 ..])) |d| {
                d2 = d;
            }
            const op = Op{ .replace = .{ .target = d1, .to = d2 } };
            return .{ i + 5, op };
        },
    }

    return null;
}

pub fn parse_instructions(io: Io, allocator: std.mem.Allocator, dir: Io.Dir, path: []const u8) !Vec(Op) {
    const data = try dir.readFileAlloc(io, path, allocator, .unlimited);
    defer allocator.free(data);
    var instructions: Vec(Op) = .empty;
    var offset: usize = 0;
    while (parse_op(data[offset..])) |res| {
        offset += res[0];
        try instructions.append(allocator, res[1]);
    }
    return instructions;
}

const expect = std.testing.expect;

test "parse_op works" {
    const inputs = [_][]const u8{
        "[0]",
        "[9->0]",
        "[*6]",
        "[/6]",
        "[oct]",
        "[bksp]",
    };
    const outputs = [_]Op{
        Op{ .append = 0 },
        Op{ .replace = .{ .target = 9, .to = 0 } },
        Op{ .multiply = 6 },
        Op{ .divide = 6 },
        .oct,
        .bksp,
    };
    for (inputs, outputs) |input, output| {
        if (parse_op(input)) |res| {
            if (expect(res[1].eql(output))) |_| {} else |err| {
                std.debug.print("{any} ({s}) Expected {any} got {any}\n", .{ err, input, output, res[1] });
                return err;
            }
        }
    }
}

test "sum_possibilities works" {
    const ops = [_]Op{
        Op{ .append = 1 },
        Op{ .multiply = 6 },
        .oct,
        .bksp,
    };
    const inputs = [_]usize{ 1, 2 };
    const outputs = [_]usize{ 1, 11 + 6 + 1 };
    for (inputs, outputs) |input, output| {
        const result = try sum_possibilities(&ops, input, std.testing.allocator);
        if (expect(result == output)) |_| {} else |err| {
            std.debug.print("Got {d} expected {d}\n", .{ result, output });
            return err;
        }
    }
}

test "base_10_octal" {
    const inputs = [_]usize{ 0, 1, 8, 12, 64 };
    const outputs = [_]usize{ 0, 1, 10, 14, 100 };
    for (inputs, outputs) |input, output| {
        const result = base_10_to_octal(input);
        if (expect(result == output)) |_| {} else |err| {
            std.debug.print("Got {d} expected {d}\n", .{ result, output });
            return err;
        }
    }
}

test "replace works" {
    const inputs = [_]usize{ 0, 1, 111, 1919 };
    const ops = [_]struct { target: u8, to: u8 }{
        .{ .target = 1, .to = 9 },
        .{ .target = 1, .to = 9 },
        .{ .target = 1, .to = 9 },
        .{ .target = 1, .to = 9 },
    };
    const outputs = [_]usize{ 0, 9, 999, 9999 };
    for (inputs, ops, outputs) |in, rep, out| {
        const res = replace_digits(in, rep.target, rep.to);
        if (expect(res == out)) |_| {} else |err| {
            std.debug.print("Got {d} expected {d}\n", .{ res, out });
            return err;
        }
    }
}
