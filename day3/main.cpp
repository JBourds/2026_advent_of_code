#include <algorithm>
#include <fstream>
#include <print>
#include <string>
#include <vector>

bool has_tree(const char c) { return '#' == c; }

auto get_corners(const std::vector<std::string> &plot, const size_t n,
                 const size_t x_offset, const size_t y_offset,
                 const size_t rotation = 0) {
    std::array<char, 4> corners{{
        plot[x_offset + rotation][y_offset],
        plot[x_offset + n][y_offset + rotation],
        plot[x_offset][y_offset + n - rotation],
        plot[x_offset + n - rotation][y_offset + n],
    }};
    return corners;
}

bool has_artificial_grove(auto corners) {
    return std::ranges::all_of(corners, has_tree);
}

int main(int argc, char **argv) {
    // Get input file
    if (argc != 2) {
        throw std::logic_error{"Must provide file input"};
    }
    std::ifstream infile;
    infile.open(argv[1]);

    // In an X x Y grid, we need to look at every N x N square for tree corners
    // 2 <= N <= min(X, Y)
    // Convolve a 2x2, 3x3, 4x4, ...
    // Determine X and Y
    std::vector<std::string> map;
    std::string line;
    while (getline(infile, line)) {
        map.push_back(std::move(line));
    }
    size_t rows{map.front().size()};
    size_t cols{map.size()};
    size_t max_n{std::min(rows, cols)};
    // Assume a well-formed input bc I'm lazy
    {
        size_t counter{};
        size_t num_squares{};
        for (size_t n = 1; n < max_n; ++n) {
            for (size_t x = 0; x < cols - n; ++x) {
                for (size_t y = 0; y < rows - n; ++y) {
                    auto corners = get_corners(map, n, x, y);
                    num_squares += has_artificial_grove(corners);
                    ++counter;
                }
            }
        }
        std::println("Part 1: {} ({} iterations)", num_squares, counter);
    }
    {
        size_t counter{};
        size_t num_squares{};
        for (size_t n = 1; n < max_n; ++n) {
            for (size_t rotation = 0; rotation < n; ++rotation) {
                for (size_t x = 0; x < cols - n; ++x) {
                    for (size_t y = 0; y < rows - n; ++y) {
                        auto corners = get_corners(map, n, x, y, rotation);
                        num_squares += has_artificial_grove(corners);
                        ++counter;
                    }
                }
            }
        }
        std::println("Part 2: {} ({} iterations)", num_squares, counter);
    }
}
