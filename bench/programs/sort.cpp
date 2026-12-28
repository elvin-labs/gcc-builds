#include <bits/stdc++.h>
using namespace std;
struct Point { int x, y; double w; };
int main() {
  mt19937_64 random(12345);
  vector<int> a(4000000);
  for (auto &x : a) x = static_cast<int>(random() % 1000000007);
  auto b = a;
  sort(a.begin(), a.end());
  stable_sort(b.begin(), b.end(), greater<>());
  vector<Point> p(1000000);
  for (auto &q : p) q = {int(random() % 1000), int(random() % 1000), double(random() % 1000) / 7};
  sort(p.begin(), p.end(), [](const Point &l, const Point &r) { return tie(l.x, l.y, l.w) < tie(r.x, r.y, r.w); });
  priority_queue<long long> queue;
  long long sum = 0;
  for (int i = 0; i < 2000000; i++) {
    queue.push(random() % 1000000);
    if (i % 3 == 2) sum += queue.top(), queue.pop();
  }
  cout << a[1234567] << ' ' << b[7654] << ' ' << p[500000].x << ' ' << p[500000].y << ' ' << sum << '\n';
}
