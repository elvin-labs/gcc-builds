#include <complex.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static atomic_int counter;

static void *work(void *arg) {
  for (int i = 0; i < 100000; i++) atomic_fetch_add(&counter, 1);
  pthread_exit(arg);
}

static int less(const void *a, const void *b) {
  return (*(const int *)a > *(const int *)b) - (*(const int *)a < *(const int *)b);
}

int main(void) {
  pthread_t threads[4];
  for (int i = 0; i < 4; i++)
    if (pthread_create(&threads[i], NULL, work, &threads[i])) return 1;
  for (int i = 0; i < 4; i++) {
    void *result;
    if (pthread_join(threads[i], &result) || result != &threads[i]) return 2;
  }
  if (counter != 400000) return 3;

  int values[] = {5, 3, 9, 1};
  qsort(values, 4, sizeof *values, less);
  if (values[0] != 1 || values[3] != 9) return 4;

  char text[64];
  snprintf(text, sizeof text, "%.10f %Lg %s", pow(2, 0.5), 1.5L, strerror(2));
  if (strcmp(text, "1.4142135624 1.5 No such file or directory")) return 5;
  if (fabs(cabs(3 + 4 * I) - 5) > 1e-12) return 6;
  puts("c ok");
  return 0;
}
