/**
 * Day 3
 *
 * Input size: X x Y
 * Best Case: XY
 *
 * Observations:
 * - Convolving squares of size N around grid, checking corners
 * - 2 <= N <= min(X, Y)
 * - For each N, we have 1 straight case and N-2 rotation cases (N - 1 total)
 * - For each N mask, there are (X - N + 1) * (Y - N + 1) placements
 *  (X = 5, Y = 5, N = 2 = (5 - 2 + 1) * (5 - 2 + 1) = 16 placements)
 * - Total placements for each N = (N - 1) * (X - N + 1) * (Y - N + 1)
 * - Total placements of N to check = sum from N = 2 to N = min(X, Y) { (N - 1)
 * * (X - N + 1) * (Y - N + 1) }
 *
 * For X = Y = 5
 * N = 2: 16 placements to check, 1 alignment (16)
 * N = 3: 9 placements to check, 2 alignments (18)
 * N = 4: 4 placements to check, 3 alignments (12)
 * N = 5: 1 placements to check, 4 alignments (4)
 * = 50 iterations
 */
#include <algorithm>
#include <fstream>
#include <map>
#include <print>
#include <string>
#include <vector>

bool has_tree(const std::vector<std::string> &map, size_t x, size_t y) {
    return '#' == map[x][y];
}

std::array<std::pair<size_t, size_t>, 4> get_corners(size_t row, size_t col,
                                                     size_t n, size_t rot) {
    const std::array<std::pair<size_t, size_t>, 4> coords{
        std::make_pair(row, col + rot),
        std::make_pair(row + rot, col + n),
        std::make_pair(row + n - rot, col),
        std::make_pair(row + n, col + n - rot),
    };
    return coords;
}

int main(int argc, char **argv) {
    // Get input file
    if (argc != 2) {
        throw std::logic_error{"Must provide file input"};
    }
    std::ifstream infile;
    infile.open(argv[1]);

    std::vector<std::string> map;
    std::string line;
    size_t ncols{0};
    size_t nrows{0};
    while (getline(infile, line)) {
        ncols = line.size();
        map.push_back(std::move(line));
        nrows += 1;
    }

    size_t max_n{std::min(nrows, ncols)};
    std::println("max n = {}", max_n);
    // Get all candidate top-left corners
    std::vector<std::pair<size_t, size_t>> queue{};
    // - 1 since we need an N of at least 2, so we can ignore last row and
    // col when looking at the N masks
    for (size_t row = 0; row < nrows - 1; ++row) {
        for (size_t col = 0; col < ncols - 1; ++col) {
            queue.emplace_back(row, col);
        }
    }

    {
        auto p1_queue{queue};
        // Look for how many possible rotations each tree plot has as the top
        // left point including rotations
        size_t count{};
        while (!p1_queue.empty()) {
            const auto [row, col] = p1_queue.back();
            p1_queue.pop_back();
            for (size_t n = 1; n < max_n; ++n) {
                if (row + n >= nrows || col + n >= ncols) {
                    break;
                }
                auto coords{get_corners(row, col, n, 0)};
                count +=
                    std::all_of(coords.begin(), coords.end(), [&map](auto p) {
                        return has_tree(map, p.first, p.second);
                    });
            }
        }
        std::println("Part 1: {}", count);
    }

    {
        auto p2_queue{queue};
        // Look for how many possible rotations each tree plot has as the top
        // left point including rotations
        size_t count{};
        while (!p2_queue.empty()) {
            const auto [row, col] = p2_queue.back();
            p2_queue.pop_back();
            for (size_t n = 1; n < max_n; ++n) {
                if (row + n >= nrows || col + n >= ncols) {
                    break;
                }
                for (size_t rot = 0; rot < n; ++rot) {
                    auto coords{get_corners(row, col, n, rot)};
                    count += std::all_of(
                        coords.begin(), coords.end(), [&map](auto p) {
                            return has_tree(map, p.first, p.second);
                        });
                }
            }
        }
        std::println("Part 2: {}", count);
    }
}
