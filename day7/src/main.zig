const std = @import("std");
const Io = std.Io;

const day7 = @import("day7");
const print = std.debug.print;

const InputError = error{NoInputFile};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena: std.mem.Allocator = init.arena.allocator();

    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 2) {
        std.debug.print("Usage: ./main <input.txt>\n", .{});
        return InputError.NoInputFile;
    }

    var rows = try day7.parse_input(Io.Dir.cwd(), args[1], io, arena);
    defer rows.deinit(arena);

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;
    const locations = try day7.part1_challenge(rows.items, arena);

    const needles = [_][]const u8{
        "SHOVEL", "X",
    };
    for (needles, 1..) |needle, part| {
        if (locations.get(needle)) |loc| {
            try stdout_writer.print("Part {d}) {any}\n", .{ part, loc });
        } else {
            try stdout_writer.print("Part {d}) NO ANSWER\n", .{part});
        }
    }

    try stdout_writer.flush();
}
