#include <bits/stdc++.h>

static int depth(int n) {
  volatile char pad[32];
  pad[0] = static_cast<char>(n);
  return n == 0 ? 0 : 1 + depth(n - 1) + (pad[0] & 0);
}

static void check(bool ok, const char *what) {
  if (!ok) {
    std::cout << "FAIL " << what << '\n';
    std::exit(1);
  }
}

int main() {
  std::vector<int> v(100000);
  std::iota(v.rbegin(), v.rend(), 0);
  std::ranges::sort(v);
  check(std::ranges::is_sorted(v), "ranges::sort");

  std::map<std::string, int> words;
  std::istringstream in("b a b c a b");
  for (std::string word; in >> word;) ++words[word];
  check(words["b"] == 3, "map");

  bool caught = false;
  try {
    (void)std::stoi("x");
  } catch (const std::invalid_argument &) {
    caught = true;
  }
  check(caught, "exceptions");

  std::mutex mutex;
  std::condition_variable ready;
  int waiting = 4;
  std::vector<std::jthread> threads;
  for (int i = 0; i < 4; ++i)
    threads.emplace_back([&] {
      std::lock_guard lock(mutex);
      if (--waiting == 0) ready.notify_one();
    });
  {
    std::unique_lock lock(mutex);
    ready.wait(lock, [&] { return waiting == 0; });
  }
  check(std::async(std::launch::async, [] { return 42; }).get() == 42, "async");

  std::thread thrower([] {
    try {
      throw 1;
    } catch (int) {
    }
  });
  thrower.join();

  std::random_device random;
  (void)random();
  check(std::format("{:>5}|{:.3f}", 42, 3.14159) == "   42|3.142", "format");
  check(std::regex_match("ab12", std::regex("[a-z]+\\d+")), "regex");
  check(std::chrono::locate_zone("Europe/Berlin") != nullptr, "time zones");
  check(depth(100000) == 100000, "recursion");
  std::cout << "c++20 ok\n";
}
