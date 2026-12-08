const std = @import("std");
const Io = std.Io;
const Vec = std.ArrayList;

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

fn parse_digit(s: []const u8) ?u8 {
    if (s.len == 0) return null;
    return std.fmt.charToDigit(s[0], 10) catch null;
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
                std.debug.print("{any} ({s}) Expected {any} got {any}", .{ err, input, output, res[1] });
            }
        }
    }
}
