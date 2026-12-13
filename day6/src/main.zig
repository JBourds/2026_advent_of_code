const std = @import("std");
const Io = std.Io;

const day6 = @import("day6");

const InputError = error{NoInputFile};

pub fn main(init: std.process.Init) !void {
    const arena: std.mem.Allocator = init.arena.allocator();

    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 2) {
        std.debug.print("Usage: ./main <input.txt>\n", .{});
        return InputError.NoInputFile;
    }

    const io = init.io;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;
    const connections = try day6.parse_input(Io.Dir.cwd(), args[1], io, arena);

    const middle: usize = try day6.part1_challenge(&connections, arena);
    try stdout_writer.print("Part 1: Middle light is {d}\n", .{middle});

    const inputs = [_]day6.Coords{
        .{ .row = 47, .col = 30 },
        .{ .row = 29, .col = 59 },
        .{ .row = 56, .col = 35 },
    };
    const search: usize = 2026;

    // const inputs = [_]day6.Coords{
    //     .{ .row = 11, .col = 20 },
    //     .{ .row = 10, .col = 22 },
    //     .{ .row = 12, .col = 20 },
    // };
    // const search: usize = 7;
    //
    const coords: day6.Coords = try day6.part2_challenge(&connections, &inputs, search, arena);
    try stdout_writer.print("Part 2: Coords for light with ID 2026 are: {any}\n", .{coords});

    try stdout_writer.flush();
}
