#include <math.h>
#include <stdio.h>
#include <string.h>
typedef struct { double x, y, z, vx, vy, vz, m; } Body;
int main(void) {
  Body b[5];
  for (int i = 0; i < 5; i++) b[i] = (Body){i * 3.1, i * 1.7 + 1, i * 0.3, 0.1 * i, 0.2, -0.05 * i, 1.0 / (i + 1)};
  for (int step = 0; step < 2500000; step++) {
    for (int i = 0; i < 5; i++)
      for (int j = i + 1; j < 5; j++) {
        double dx = b[i].x - b[j].x, dy = b[i].y - b[j].y, dz = b[i].z - b[j].z;
        double d2 = dx * dx + dy * dy + dz * dz + 0.01, mag = 0.001 / (d2 * sqrt(d2));
        b[i].vx -= dx * b[j].m * mag, b[i].vy -= dy * b[j].m * mag, b[i].vz -= dz * b[j].m * mag;
        b[j].vx += dx * b[i].m * mag, b[j].vy += dy * b[i].m * mag, b[j].vz += dz * b[i].m * mag;
      }
    for (int i = 0; i < 5; i++) b[i].x += 0.001 * b[i].vx, b[i].y += 0.001 * b[i].vy, b[i].z += 0.001 * b[i].vz;
  }
  double sum = 0;
  for (int i = 1; i < 8000000; i++) sum += sin(i) * cos(i * 0.5) + exp(-i * 1e-6) + log(i);
  static char text[1 << 20];
  size_t length = 0;
  for (int i = 0; i < 3000; i++) {
    memset(text, 'a' + i % 26, sizeof text - 1);
    length += strlen(text) + (memchr(text, 'z' + 1, sizeof text) != NULL);
  }
  printf("%.3f %.3e %zu\n", b[0].x, sum, length);
  return 0;
}
