const std = @import("std");
const Io = std.Io;

const day5 = @import("day5");

const InputError = error{
    NoInputFile,
};

pub fn main(init: std.process.Init) !void {
    const arena: std.mem.Allocator = init.arena.allocator();

    // Accessing command line arguments:
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 2) {
        return InputError.NoInputFile;
    }

    // In order to do I/O operations need an `Io` instance.
    const io = init.io;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    // Part 1
    // Sum of every number that is reachable
    var instructions = try day5.parse_instructions(io, arena, std.Io.Dir.cwd(), args[1]);
    defer instructions.deinit(arena);
    try stdout_writer.print("Parsed {d} instructions: {any}\n", .{ instructions.items.len, instructions.items });

    // Tree of operations with max depth of 3
    // Need to avoid duplicating results
    const part1_answer = try day5.sum_possibilities(instructions.items, 3, null, arena);
    try stdout_writer.print("Part 1): {d}\n", .{part1_answer});

    // Part 2
    const part2_answer = try day5.sum_possibilities(instructions.items, null, 10000, arena);
    try stdout_writer.print("Part 2): {d}\n", .{part2_answer});

    try stdout_writer.flush(); // Don't forget to flush!
}
