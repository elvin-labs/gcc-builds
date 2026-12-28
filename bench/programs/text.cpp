#include <bits/stdc++.h>
using namespace std;
int main() {
  mt19937 random(99);
  stringstream file;
  for (int i = 0; i < 1000000; i++) file << random() % 1000000 << (i % 10 == 9 ? '\n' : ' ');
  long long sum = 0, x;
  while (file >> x) sum = (sum * 31 + x) % 1000000007;
  string text;
  for (int i = 0; i < 3000000; i++) text += static_cast<char>('a' + random() % 4);
  vector<int> next(text.size());
  for (size_t i = 1, k = 0; i < text.size(); i++) {
    while (k && text[i] != text[k]) k = next[k - 1];
    if (text[i] == text[k]) k++;
    next[i] = static_cast<int>(k);
  }
  size_t found = 0;
  for (size_t at = text.find("abcd"); at != string::npos; at = text.find("abcd", at + 1)) found++;
  cout << sum << ' ' << *max_element(next.begin(), next.end()) << ' ' << found << '\n';
  for (int i = 0; i < 200000; i++) cout << next[i] << (i % 20 == 19 ? '\n' : ' ');
}
