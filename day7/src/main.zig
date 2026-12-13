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

    var lines = try day7.parse_input(Io.Dir.cwd(), args[1], io, arena);
    defer lines.deinit(arena);
    for (lines.items) |line| {
        print("{any}\n", .{line});
    }

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    try stdout_writer.flush();
}
