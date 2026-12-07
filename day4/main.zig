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

fn all_chars_fold(label: []u8, fold_c: u8, jump: usize) ?u8 {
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
fn process_label(label: []u8) !u64 {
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
    // Read the file in
    const io = init.io;
    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: std.Io.File.Writer = .init(.stdout(), io, &stdout_buffer);

    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 2) {
        return InputError.NoInputFile;
    }

    const file = try std.Io.Dir.openFile(std.Io.Dir.cwd(), io, args[1], .{ .mode = .read_only });
    defer file.close(io);
    var buf: [64]u8 = undefined;
    var reader = file.reader(io, &buf);

    var required_instructions: u64 = 0;
    const stdout_writer = &stdout_file_writer.interface;
    while (try reader.interface.takeDelimiter('\n')) |raw| {
        const instructions_needed = try process_label(raw);
        try stdout_writer.print("{s}: {d}\n", .{ raw, instructions_needed });
        required_instructions += instructions_needed;
    }
    try stdout_writer.print("Part 1) {d}\n", .{required_instructions});
    try stdout_writer.flush();
}

const expect = std.testing.expect;
