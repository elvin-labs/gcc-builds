#include <bits/stdc++.h>
using namespace std;
const long long MOD = 1000000007;
int main() {
  mt19937 random(5);
  const int n = 150000, m = 600000;
  vector<vector<pair<int, int>>> edges(n);
  for (int i = 0; i < m; i++) {
    int u = random() % n, v = random() % n, w = random() % 1000 + 1;
    edges[u].push_back({v, w});
    edges[v].push_back({u, w});
  }
  vector<long long> dist(n, LLONG_MAX);
  priority_queue<pair<long long, int>, vector<pair<long long, int>>, greater<>> queue;
  queue.push({dist[0] = 0, 0});
  while (!queue.empty()) {
    auto [d, u] = queue.top();
    queue.pop();
    if (d != dist[u]) continue;
    for (auto [v, w] : edges[u])
      if (d + w < dist[v]) queue.push({dist[v] = d + w, v});
  }
  vector<long long> ways(200001);
  ways[0] = 1;
  for (int coin = 1; coin <= 1500; coin++)
    for (int s = coin; s <= 200000; s++) ways[s] = (ways[s] + ways[s - coin]) % MOD;
  vector<bool> composite(20000001);
  int primes = 0;
  for (int i = 2; i <= 20000000; i++) {
    if (composite[i]) continue;
    primes++;
    for (long long j = 1LL * i * i; j <= 20000000; j += i) composite[j] = true;
  }
  long long far = 0;
  for (auto d : dist) if (d != LLONG_MAX) far = max(far, d);
  cout << far << ' ' << ways[200000] << ' ' << primes << '\n';
}
