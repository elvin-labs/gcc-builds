// Newer, template-heavy library parts: mostly a test of the compiler itself.
#include <bits/stdc++.h>
using namespace std;
struct Item { string name; int count; double price; };
int main() {
  vector<Item> items;
  for (int i = 0; i < 200000; i++) items.push_back({format("item{:06}", (i * 7919) % 200000), i % 97, i / 3.0});
  ranges::sort(items, {}, &Item::name);
  auto wanted = items | views::filter([](const Item &i) { return i.count % 2 == 0; }) |
                views::transform([](const Item &i) { return i.count * i.price; });
  double sum = 0;
  for (double v : wanted) sum += v;
  regex pattern("item0*([1-9][0-9]*)5");
  int matched = 0;
  for (int i = 0; i < 20000; i++) matched += regex_match(items[i].name, pattern);
  variant<int, string> v = "text"s;
  optional<int> size = visit([](auto &x) -> int { if constexpr (is_same_v<decay_t<decltype(x)>, string>) return x.size(); else return x; }, v);
  cout << format("{:.3f} {} {}\n", sum, matched, *size);
}
