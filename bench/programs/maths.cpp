#include <bits/stdc++.h>
using namespace std;
using Matrix = vector<vector<double>>;
int main() {
  double total = 0;
  for (int i = 1; i <= 6000000; i++) {
    double x = i * 1e-3;
    total += sin(x) * exp(-x * 1e-3) + log(x) + pow(x, 0.3) + sqrt(x) + atan2(x, 2);
  }
  const int n = 350;
  Matrix a(n, vector<double>(n)), b = a, c = a;
  for (int i = 0; i < n; i++)
    for (int j = 0; j < n; j++) a[i][j] = (i * j) % 17, b[i][j] = (i + j) % 13;
  for (int i = 0; i < n; i++)
    for (int k = 0; k < n; k++)
      for (int j = 0; j < n; j++) c[i][j] += a[i][k] * b[k][j];
  complex<double> z = 1;
  for (int i = 0; i < 3000000; i++) z = z * polar(1.0, 1e-3) + complex<double>(1e-9, 0);
  printf("%.6e %.0f %.6f\n", total, c[n - 1][n - 1], abs(z));
}
