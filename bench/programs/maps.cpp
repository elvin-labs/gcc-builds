#include <bits/stdc++.h>
using namespace std;
int main() {
  mt19937 random(7);
  map<int, int> tree;
  unordered_map<string, int> words;
  set<pair<int, int>> pairs;
  for (int i = 0; i < 500000; i++) {
    tree[random() % 300000]++;
    words[to_string(random() % 200000) + "abc"] += i % 5;
    pairs.insert({int(random() % 2000), int(random() % 2000)});
  }
  long long sum = 0;
  for (auto &[k, v] : tree) sum += 1LL * k * v;
  for (auto &[k, v] : words) sum += v * static_cast<long long>(k.size());
  for (int i = 0; i < 500000; i++) {
    auto it = tree.lower_bound(random() % 300000);
    if (it != tree.end()) sum ^= it->second;
    sum += pairs.count({int(random() % 2000), int(random() % 2000)});
  }
  cout << tree.size() << ' ' << words.size() << ' ' << pairs.size() << ' ' << sum << '\n';
}
