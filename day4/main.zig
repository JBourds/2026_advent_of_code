// Day 4 Advent of Code - Shortest Barcode
//
// Want to give the shortest sequence of instructions, where each instruction
// is a set of colors. Inelligible colors can be whatever you want them.
// Want to figure out the biggest chunks we can give at a time:
//  - Each instruction is a single color
//  - Barcode programs consist of 1+ instructions it repeats until length is satisfied
//  - Each barcode is independent
//  - Identify repeated substrings
//  - Greedy, since we only print what is in front of us at once
//  - ? should be replaced with something that makes us allowed to do bigger chunk

const std = @import("std");
const Vec = std.ArrayList;

const InputError = error{
    NoInputFile,
    NoPartNumber,
    InvalidPartNumber,
};

fn folding_char(fold_c: u8, target: u8) ?u8 {
    if (fold_c == target or target == '?') {
        return fold_c;
    } else if (fold_c == '?') {
        return target;
    } else {
        return null;
    }
}

fn all_chars_fold(label: []const u8, fold_c: u8, jump: usize) ?u8 {
    var i: usize = 0;
    var c = fold_c;
    while (i < label.len) {
        const res = folding_char(c, label[i]);
        if (res == null) {
            return null;
        }
        c = res.?;
        i += jump;
    }
    return c;
}

// Figure out how many instructions are required for this label
fn process_label(label: []const u8) !u64 {
    const first_c = label[0];
    for (1..label.len) |jump| {
        if (all_chars_fold(label[jump..], first_c, jump)) |_| {
            // Check is every character between folds too
            var found_answer = true;
            for (1..jump) |i| {
                if (i + jump > label.len) break;
                if (all_chars_fold(label[i + jump ..], label[i], jump)) |_| {
                    continue;
                } else {
                    found_answer = false;
                    break;
                }
            }
            if (found_answer) return jump;
        }
    }

    return label.len;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const dir = std.Io.Dir;
    const alloc = init.arena.allocator();

    // Validate CLI args
    const args = try init.minimal.args.toSlice(alloc);
    if (args.len < 2) {
        return InputError.NoInputFile;
    } else if (args.len < 3) {
        return InputError.NoPartNumber;
    }
    const part = try std.fmt.parseInt(u8, args[2], 10);
    if (part != 1 and part != 2) {
        return InputError.InvalidPartNumber;
    }

    // Read in file
    const file = try dir.openFile(dir.cwd(), io, args[1], .{ .mode = .read_only });
    defer file.close(io);
    var buf: [100000]u8 = undefined;
    var reader = file.reader(io, &buf);
    var lines: Vec([]const u8) = .empty;
    defer {
        for (lines.items) |line| alloc.free(line);
        lines.deinit(alloc);
    }
    while (try reader.interface.takeDelimiter('\n')) |line| {
        try lines.append(alloc, try alloc.dupe(u8, line));
    }

    var required_instructions: u64 = 0;
    if (part == 1) {
        var len: usize = 0;
        for (lines.items) |line| {
            required_instructions += try process_label(line);
            len += line.len;
        }
    } else {
        var concatenated: Vec(u8) = .empty;
        defer concatenated.deinit(alloc);
        for (lines.items) |line| {
            try concatenated.appendSlice(alloc, line);
        }
        required_instructions += try process_label(concatenated.items);
    }

    std.debug.print("Part {d}) {d}\n", .{ part, required_instructions });
}

const expect = std.testing.expect;
