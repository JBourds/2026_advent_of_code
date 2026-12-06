#include <algorithm>
#include <cstdio>
#include <fstream>
#include <functional>
#include <iterator>
#include <map>
#include <numeric>
#include <print>
#include <ranges>
#include <stdexcept>
#include <utility>
#include <vector>

constexpr size_t N{3};

int main(int argc, char **argv) {
    // Get input file
    if (argc != 2) {
        throw std::logic_error{"Must provide file input"};
    }
    std::ifstream infile;
    infile.open(argv[1]);
    std::map<std::string, size_t> counts;
    std::string id{};
    while (getline(infile, id)) {
        counts.try_emplace(id, 0);
        ++counts[id];
    }

    // Sort by (number, name)
    auto flip = [](auto p) { return std::make_pair(p.second, p.first); };
    auto counts_it{counts | std::views::transform(flip)};
    std::vector<std::pair<size_t, std::string>> counts_vec{
        counts_it.cbegin(),
        counts_it.cend(),
    };
    std::sort(counts_vec.begin(), counts_vec.end());

    // Convert vector to ID integers and accumulate first/last N product
    auto get_id_as_size_t = [](std::pair<size_t, std::string> p) {
        return std::stoull(p.second);
    };
    auto ids{counts_vec | std::views::transform(get_id_as_size_t)};
    auto last_n{ids | std::views::reverse | std::views::take(N)};
    std::println("{} most common: {}", N,
                 std::accumulate(last_n.begin(), last_n.end(), 1uz,
                                 std::multiplies<size_t>()));
    auto first_n{ids | std::views::take(N)};
    std::println("{} least common: {}", N,
                 std::accumulate(first_n.begin(), first_n.end(), 1uz,
                                 std::multiplies<size_t>()));
}
