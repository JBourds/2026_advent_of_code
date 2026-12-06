#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <print>
#include <ranges>
#include <stdexcept>

enum Color { Red, Orange, Yellow, Green, Blue, Violet, NumColors };

Color char_to_color(const char c) {
    switch (c) {
        case 'r':
            return Red;
        case 'o':
            return Orange;
        case 'y':
            return Yellow;
        case 'g':
            return Green;
        case 'b':
            return Blue;
        case 'v':
            return Violet;
        default: {
            throw std::runtime_error{"Invalid input character '" +
                                     std::string{c} + "'"};
        }
    }
}

char color_to_char(const Color c) {
    switch (c) {
        case Red:
            return 'r';
        case Orange:
            return 'o';
        case Yellow:
            return 'y';
        case Green:
            return 'g';
        case Blue:
            return 'b';
        case Violet:
            return 'v';
        case NumColors:
            throw std::logic_error{"NumColors not a valid color"};
    }
}

size_t waypoints_between(const Color start, const Color end) {
    if (end > start) {
        return end - start;
    } else {
        return end + NumColors - start;
    }
}

Color furthest_color(const Color from) {
    return static_cast<Color>((from + Violet) % NumColors);
}

int main(int argc, char **argv) {
    // Get input file
    if (argc != 2) {
        throw std::logic_error{"Must provide file input"};
    }
    std::ifstream infile;
    infile.open(argv[1]);
    std::map<std::string, size_t> counts;
    std::string program{};
    if (!getline(infile, program)) {
        throw std::runtime_error("Cannot load robot program!");
    }

    // Part 1) How far does the current program make the robot go?
    {
        size_t total_moved{};
        Color prev{Red};
        for (const Color next :
             program | std::views::transform(char_to_color)) {
            size_t moved{waypoints_between(prev, next)};
            std::println("{} -> {} ({})", (int)prev, (int)next, moved);
            total_moved += moved;
            prev = next;
        }
        std::println("Part 1 Answer: {}", total_moved);
    }

    // Part 2) How far COULD the program make the program go with rearranging?
    // - When we are on a color, keep taking it for max move
    // - When we run out of a color, try to pick the next largest move
    {
        std::array<size_t, NumColors> color_counts;
        for (const Color c : program | std::views::transform(char_to_color)) {
            ++color_counts[c];
        }
        for (const auto &[i, count] : color_counts | std::views::enumerate) {
            std::println("{}: {}", i, count);
        }

        // Start from red, take the biggest jump between each color until we
        // have exhausted all colors (would get back to Red)
        Color prev{Red};
        size_t max_movement{color_counts[prev] * waypoints_between(prev, prev)};
        std::string new_program(color_counts[prev], color_to_char(prev));
        Color next{furthest_color(prev)};
        while (Red != next) {
            size_t num{color_counts[next]};
            if (num) {
                std::println("{} -> {}", (int)prev, (int)next);
                max_movement += waypoints_between(prev, next);
                max_movement += (num - 1) * waypoints_between(next, next);
                new_program += std::string(num, color_to_char(next));
                prev = next;
                next = furthest_color(prev);
            } else {
                next = furthest_color(next);
            }
        }
        std::println("Part 2 Program: {}", new_program);
        std::println("Part 2 Answer: {}", max_movement);
    }
}
