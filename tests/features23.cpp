#include <atomic>
#include <expected>
#include <generator>
#include <iostream>
#include <numeric>
#include <print>
#include <stacktrace>
#include <vector>
#if __GNUC__ >= 15 // new in GCC 15
#include <flat_map>
#include <mdspan>
#endif

static std::generator<int> numbers(int n) {
  for (int i = 0; i < n; ++i) co_yield i;
}

int main() {
  int sum = 0;
  for (int n : numbers(10)) sum += n;
  if (sum != 45) return 1;

#if __GNUC__ >= 15
  std::flat_map<int, int> map{{2, 1}, {1, 2}};
  if (map.begin()->first != 1) return 2;

  std::vector<int> cells(6);
  std::mdspan grid(cells.data(), 2, 3);
  grid[1, 2] = 7;
  if (cells[5] != 7) return 3;
#endif

  long total = 0;
#pragma omp parallel for reduction(+ : total)
  for (int i = 0; i < 1000; ++i) total += i;
  if (total != 499500) return 4;

  std::expected<int, int> bad = std::unexpected(3);
  if (bad.has_value() || bad.error() != 3) return 5;
  std::println("c++23 ok");
}
