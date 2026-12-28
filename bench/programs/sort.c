#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define N 2000000
static unsigned seed = 42;
static unsigned next(void) { return seed = seed * 1664525u + 1013904223u; }
static int less(const void *a, const void *b) {
  unsigned x = *(const unsigned *)a, y = *(const unsigned *)b;
  return (x > y) - (x < y);
}
static void merge_sort(unsigned *a, unsigned *t, int n) {
  if (n < 2) return;
  int h = n / 2, i = 0, j = h, k = 0;
  merge_sort(a, t, h);
  merge_sort(a + h, t, n - h);
  while (i < h && j < n) t[k++] = a[i] <= a[j] ? a[i++] : a[j++];
  while (i < h) t[k++] = a[i++];
  while (j < n) t[k++] = a[j++];
  memcpy(a, t, n * sizeof *a);
}
int main(void) {
  unsigned *a = malloc(N * sizeof *a), *b = malloc(N * sizeof *b), *t = malloc(N * sizeof *t);
  for (int i = 0; i < N; i++) a[i] = b[i] = next() >> 3;
  qsort(a, N, sizeof *a, less);
  merge_sort(b, t, N);
  unsigned long long sum = memcmp(a, b, N * sizeof *a) != 0;
  for (int i = 0; i < N; i++) sum = sum * 31 + a[i];
  printf("%u %u %llu\n", a[0], a[N / 2], sum);
  return 0;
}
