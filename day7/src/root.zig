//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;
const Vec = std.ArrayList;
const StrMap = std.StringHashMap;
const print = std.debug.print;
const talloc = std.testing.allocator;
const expect = std.testing.expect;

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

const Between = struct {
    a: []const u8,
    b: []const u8,
};

const Direction = union(enum) {
    absolute: Coords,
    relative: Relative,
    between: Between,

    pub fn get_connections(self: Direction) [2]?[]const u8 {
        return switch (self) {
            .relative => |rel| .{ rel.to, null },
            .absolute => .{ null, null },
            .between => |bet| .{ bet.a, bet.b },
        };
    }
};

const Row = struct {
    location: []const u8,
    direction: Direction,

    pub fn get_connections(self: Row) [3]?[]const u8 {
        var connections: [3]?[]const u8 = .{ self.location, null, null };
        for (self.direction.get_connections(), 1..) |conn, i| {
            if (conn == null) break;
            connections[i] = conn;
        }
        return connections;
    }
};

const ParseError = error{
    NoLocation,
    MalformedInput,
    NoShovel,
};

const InputError = error{
    ContradictingPositions,
};

const SolverError = error{
    OutOfRows,
    UnknownColumn,
    Contradiction,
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

pub fn print_matrix(mat: []f64, cols: usize) void {
    for (mat, 0..) |num, i| {
        if (i % cols == 0) {
            std.debug.print("\n", .{});
        }
        std.debug.print("{d:>4} ", .{num});
    }
    std.debug.print("\n", .{});
}

fn is_zero(num: f64) bool {
    return @abs(num) < 0.0001;
}

const Solver = struct {
    // 0-indexed column map
    col_map: *const StrMap(u32),
    _nrows: usize,
    // Flattened, concatenated X and Y matrices
    // First element in each row is the coeff
    matrix: []f64,
    alloc: std.mem.Allocator,
    curr: usize,

    pub fn new(col_map: *const StrMap(u32), rows: usize, alloc: std.mem.Allocator) !Solver {
        const n = 2 * rows * (1 + col_map.count());
        const matrix = try alloc.alloc(f64, n);
        @memset(matrix, 0);
        return .{ .col_map = col_map, ._nrows = rows, .matrix = matrix, .alloc = alloc, .curr = 0 };
    }

    pub fn add_row(self: *Solver, row: Row) !void {
        switch (row.direction) {
            .absolute => |coords| try self.add_absolute_eq(row.location, coords),
            .relative => |rel| try self.add_relative_eq(row.location, rel),
            .between => |bet| try self.add_between_eq(row.location, bet),
        }
    }

    fn get_col(self: *Solver, name: []const u8) !usize {
        return self.col_map.get(name) orelse return SolverError.UnknownColumn;
    }

    fn add_absolute_eq(self: *Solver, loc: []const u8, coords: Coords) !void {
        const col = try self.get_col(loc);
        var x_row = self.get_x_row(self.curr);
        var y_row = self.get_y_row(self.curr);
        const coeff_idx = self.ncols() - 1;
        x_row[coeff_idx] = @floatFromInt(coords.x);
        y_row[coeff_idx] = @floatFromInt(coords.y);
        x_row[col] = 1;
        y_row[col] = 1;
        self.curr += 1;
    }

    fn add_relative_eq(self: *Solver, loc: []const u8, rel: Relative) !void {
        const dst_col = try self.get_col(loc);
        const ref_col = try self.get_col(rel.to);
        var x_row = self.get_x_row(self.curr);
        var y_row = self.get_y_row(self.curr);
        const coeff_idx = self.ncols() - 1;
        x_row[coeff_idx] = @floatFromInt(rel.x);
        x_row[dst_col] = 1;
        x_row[ref_col] = -1;
        y_row[coeff_idx] = @floatFromInt(rel.y);
        y_row[dst_col] = 1;
        y_row[ref_col] = -1;
        self.curr += 1;
    }

    fn add_between_eq(self: *Solver, loc: []const u8, bet: Between) !void {
        const dst_col = try self.get_col(loc);
        const a_col = try self.get_col(bet.a);
        const b_col = try self.get_col(bet.b);
        const coeff_idx = self.ncols() - 1;

        var x_row = self.get_x_row(self.curr);
        x_row[coeff_idx] = 0;
        x_row[dst_col] = -2;
        x_row[a_col] = 1;
        x_row[b_col] = 1;

        var y_row = self.get_y_row(self.curr);
        y_row[coeff_idx] = 0;
        y_row[dst_col] = -2;
        y_row[a_col] = 1;
        y_row[b_col] = 1;

        self.curr += 1;
    }

    pub fn ncols(self: *Solver) usize {
        return self.col_map.count() + 1;
    }
    pub fn nrows(self: *Solver) usize {
        return self._nrows;
    }
    pub fn arr_len(self: *Solver) usize {
        return self.nrows() * self.ncols();
    }

    fn X(self: *Solver) []f64 {
        return self.matrix[0..self.arr_len()];
    }
    fn Y(self: *Solver) []f64 {
        return self.matrix[self.arr_len()..];
    }
    fn get_row(matrix: []f64, cols: usize, row: usize) []f64 {
        const start = row * cols;
        const end = start + cols;
        return matrix[start..end];
    }
    pub fn print_x(self: *Solver) void {
        print("X:\n", .{});
        print_matrix(self.X(), self.ncols());
    }
    pub fn print_y(self: *Solver) void {
        print("Y:\n", .{});
        print_matrix(self.Y(), self.ncols());
    }
    fn get_x_row(self: *Solver, row: usize) []f64 {
        return Solver.get_row(self.X(), self.ncols(), row);
    }
    fn get_y_row(self: *Solver, row: usize) []f64 {
        return Solver.get_row(self.Y(), self.ncols(), row);
    }

    pub fn drop(self: *Solver) void {
        self.alloc.free(self.matrix);
    }

    fn gaussian_elimination(mat: []f64, rows: usize, cols: usize) !void {
        // Modifies matrix to be upper-triangular
        // We may have more columns than rows, since each equation can
        // introduce multiple variables.
        var col: usize = 0;
        var row: usize = 0;
        while (row < rows and col < cols - 1) {
            const dst = Solver.get_row(mat, cols, row);
            // Find the maximal pivot element
            var pivot_element: f64 = dst[col];
            var pivot_row: usize = row;
            var i = row + 1;
            while (i < rows) {
                const row_vec = Solver.get_row(mat, cols, i);
                if (@abs(row_vec[col]) > @abs(pivot_element)) {
                    pivot_element = row_vec[col];
                    pivot_row = i;
                }
                i += 1;
            }
            // No pivot, this will be a free variable we can arbitrarily
            // assign later
            if (is_zero(pivot_element)) {
                col += 1;
                continue;
            }

            // Swap the pivot element then reduce rows below it
            if (pivot_row != row) {
                const s2 = Solver.get_row(mat, cols, pivot_row);
                for (0..dst.len) |j| {
                    const tmp = dst[j];
                    dst[j] = s2[j];
                    s2[j] = tmp;
                }
            }

            // Reduce the rows below this one
            for (row + 1..rows) |row_index| {
                const row_to_reduce = Solver.get_row(mat, cols, row_index);
                const piv_scalar = row_to_reduce[col];
                const factor = piv_scalar / pivot_element;
                for (0..row_to_reduce.len) |j| {
                    row_to_reduce[j] -= factor * dst[j];
                }
            }

            col += 1;
            row += 1;
        }
    }

    fn back_substitution(solution: []f64, mat: []f64) !void {
        const cols = solution.len + 1;
        const rows = mat.len / cols;
        var row: usize = rows;
        while (row != 0) {
            row -= 1;
            const curr = Solver.get_row(mat, cols, row);
            const rhs_sum = curr[cols - 1];
            const found_leftmost =
                for (0..solution.len) |col| {
                    if (is_zero(curr[col])) continue;
                    // Use substitution to sum the columns to the RHS of our pivot
                    var lhs_sum: f64 = 0;
                    for (col + 1..cols - 1) |i| {
                        lhs_sum += curr[i] * solution[i];
                    }
                    solution[col] = (rhs_sum - lhs_sum) / curr[col];
                    break true;
                } else false;
            if (!found_leftmost and rhs_sum != 0) {
                return SolverError.Contradiction;
            }
        }
    }

    pub fn solve(self: *Solver, alloc: std.mem.Allocator) !StrMap(Coords) {
        const rows = self.nrows();
        const cols = self.ncols();
        try Solver.gaussian_elimination(self.X(), rows, cols);
        try Solver.gaussian_elimination(self.Y(), rows, cols);

        const nvars = cols - 1;
        const solutions = try alloc.alloc(f64, 2 * nvars);
        defer alloc.free(solutions);
        @memset(solutions, 0);
        const x_solutions = solutions[0..nvars];
        try Solver.back_substitution(x_solutions, self.X());
        const y_solutions = solutions[nvars .. nvars + nvars];
        try Solver.back_substitution(y_solutions, self.Y());

        var found: StrMap(Coords) = .init(alloc);
        errdefer found.deinit();
        var it = self.col_map.iterator();
        while (it.next()) |entry| {
            const x = x_solutions[entry.value_ptr.*];
            const y = y_solutions[entry.value_ptr.*];
            try found.put(entry.key_ptr.*, .{ .x = @trunc(x), .y = @trunc(y) });
        }
        return found;
    }
};

pub fn part1_challenge(rows: []const Row, alloc: std.mem.Allocator) !StrMap(Coords) {
    // Build up a map of name -> column index to locate where a row's column is
    // in within the matrix
    var cols: StrMap(u32) = .init(alloc);
    defer cols.deinit();
    for (rows) |r| {
        for (r.get_connections()) |conn_opt| {
            const conn = conn_opt orelse break;
            if (!cols.contains(conn)) try cols.put(conn, cols.count());
        }
    }

    // Matrices for solving X and Y
    var solver: Solver = try .new(&cols, rows.len, alloc);
    defer solver.drop();

    for (rows) |r| {
        try solver.add_row(r);
    }
    const found = try solver.solve(alloc);

    return found;
}

test "solver_rows_work" {
    var col_map: StrMap(u32) = .init(talloc);
    defer col_map.deinit();
    try col_map.put("A", 0);
    try col_map.put("B", 1);
    try col_map.put("C", 2);
    const equations = [_]Row{
        .{ .location = "A", .direction = .{ .absolute = .{ .x = 7, .y = 14 } } },
        .{ .location = "B", .direction = .{ .relative = .{ .to = "A", .x = 5, .y = 6 } } },
        .{ .location = "C", .direction = .{ .absolute = .{ .x = 7, .y = 14 } } },
    };
    var solver = try Solver.new(&col_map, equations.len, talloc);
    defer solver.drop();
    for (equations) |eq| {
        try solver.add_row(eq);
    }
    var solution = try solver.solve(talloc);
    defer solution.deinit();

    const inputs = [_][]const u8{ "A", "B", "C" };
    const expected = [_]Coords{
        .{
            .x = 7,
            .y = 14,
        },
        .{
            .x = 12,
            .y = 20,
        },
        .{
            .x = 7,
            .y = 14,
        },
    };

    for (inputs, expected) |name, exp| {
        const actual = solution.get(name).?;
        try expect(std.meta.eql(actual, exp));
    }
}

test "gaussian_elimination" {
    const solution = try talloc.alloc(f64, 3);
    defer talloc.free(solution);
    var mat = [_]f64{
        1, 2, 1, 2,
        2, 6, 1, 7,
        1, 1, 4, 3,
    };
    const expected = [_]f64{
        2, 6,  1,  7,
        0, -4, 7,  -1,
        0, 0,  10, 10,
    };
    try Solver.gaussian_elimination(&mat, 3, 4);
    try expect(std.mem.eql(f64, &mat, &expected));
}

test "back_substitution" {
    const solution = try talloc.alloc(f64, 3);
    defer talloc.free(solution);
    @memset(solution, 0);
    var input = [_]f64{
        1, 2, 1,  2,
        0, 2, -1, 3,
        0, 0, 5,  5,
    };
    const expected = [_]f64{ -3, 2, 1 };
    try Solver.back_substitution(solution, &input);
    try expect(std.mem.eql(f64, solution, &expected));
}
