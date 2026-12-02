/*
 * Microbenchmark de la hipotesis de cache de la skip list (Etapa II).
 * Misma estructura que pg_skiplist.c (p = 0.5, MAX_LEVEL 20, nodo {int32 key, int32 value, forward**}),
 * pero fuera de PostgreSQL, para controlar UNA sola variable: el orden de reserva en memoria.
 *   - "seq": claves insertadas en orden ascendente -> nodos vecinos en clave quedan vecinos en memoria.
 *   - "rnd": mismas claves insertadas en orden aleatorio -> nodos vecinos en clave quedan dispersos.
 * Las reservas imitan a palloc: tamano redondeado a potencia de 2 + 8 bytes de cabecera, desde un arreglo contiguo.
 * Mide: ns por busqueda, nodos visitados por busqueda (comparaciones) y ns por nodo visitado.
 * Tambien mide la latencia de acceso a memoria (pointer chasing) segun el tamano de la zona de trabajo.
 * Uso: ./skiplist_cache > salida.csv      (compilar: gcc -O2 -o skiplist_cache skiplist_cache.c)
 * Salida CSV: tipo,orden,n,rep,ns_busqueda,nodos_por_busqueda,ns_por_nodo,bytes_estructura
 */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <time.h>

#define MAX_LEVEL 20
#define REPS 5
#define Q 1000000

typedef struct Node { int32_t key, value; struct Node **fwd; } Node;
static unsigned char *arena; static size_t apos;
static uint64_t rs = 88172645463325252ULL;
static inline uint64_t rnd64(void){ rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static double now(void){ struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec*1e9 + t.tv_nsec; }

static void *pal(size_t sz){ size_t c = 8; while (c < sz) c <<= 1; void *p = arena + apos + 8; apos += c + 8; return p; }
static int rlevel(void){ int l = 0; while ((rnd64() & 1) && l < MAX_LEVEL) l++; return l; }

typedef struct { Node *head; int level; } SL;
static void sl_insert(SL *s, int32_t key){
  Node *upd[MAX_LEVEL+1], *x = s->head; int i;
  for (i = s->level; i >= 0; i--) { while (x->fwd[i] && x->fwd[i]->key < key) x = x->fwd[i]; upd[i] = x; }
  int lv = rlevel();
  if (lv > s->level) { for (i = s->level+1; i <= lv; i++) upd[i] = s->head; s->level = lv; }
  Node *n = pal(sizeof(Node)); n->key = key; n->value = key; n->fwd = pal(sizeof(Node*) * (lv+1));
  for (i = 0; i <= lv; i++) { n->fwd[i] = upd[i]->fwd[i]; upd[i]->fwd[i] = n; }
}
static inline int sl_search(const SL *s, int32_t key){
  Node *x = s->head; int i;
  for (i = s->level; i >= 0; i--) while (x->fwd[i] && x->fwd[i]->key < key) x = x->fwd[i];
  x = x->fwd[0]; return x && x->key == key;
}
static long sl_steps(const SL *s, int32_t key){  /* nodos distintos de la cabecera examinados */
  Node *x = s->head; long st = 0; int i;
  for (i = s->level; i >= 0; i--) while (x->fwd[i]) { st++; if (x->fwd[i]->key < key) x = x->fwd[i]; else break; }
  return st + 1;
}

static void run_sl(int ordered, long n){
  int32_t *keys = malloc(n * sizeof(int32_t)), *ins = malloc(n * sizeof(int32_t)), *qs = malloc(Q * sizeof(int32_t));
  long i; for (i = 0; i < n; i++) keys[i] = (int32_t)(i * 10 + 10);
  memcpy(ins, keys, n * sizeof(int32_t));
  if (!ordered) for (i = n-1; i > 0; i--) { long j = rnd64() % (i+1); int32_t t = ins[i]; ins[i] = ins[j]; ins[j] = t; }
  for (i = 0; i < Q; i++) qs[i] = keys[rnd64() % n];
  size_t cap = (size_t)n * 160 + 4096; arena = malloc(cap); memset(arena, 0, cap); apos = 0;
  SL s; s.level = 0; s.head = pal(sizeof(Node)); s.head->fwd = pal(sizeof(Node*) * (MAX_LEVEL+1)); memset(s.head->fwd, 0, sizeof(Node*)*(MAX_LEVEL+1));
  for (i = 0; i < n; i++) sl_insert(&s, ins[i]);
  long hits = 0, steps = 0; for (i = 0; i < 100000; i++) steps += sl_steps(&s, qs[i]);
  double spn = (double)steps / 100000, v[REPS]; int r;
  for (r = 0; r <= REPS; r++) {          /* r = 0 calentamiento */
    double t0 = now(); for (i = 0; i < Q; i++) hits += sl_search(&s, qs[i]); double t1 = now();
    if (r > 0) v[r-1] = (t1 - t0) / Q;
    if (r > 0) printf("skiplist,%s,%ld,%d,%.1f,%.2f,%.2f,%zu\n", ordered ? "seq" : "rnd", n, r, v[r-1], spn, v[r-1]/spn, apos);
  }
  if (hits != (long)Q * (REPS+1)) { fprintf(stderr, "ERROR: busquedas fallidas\n"); exit(1); }
  free(arena); free(keys); free(ins); free(qs);
}
/* Latencia de acceso a memoria: recorrido de un ciclo aleatorio de punteros sobre una zona de 'bytes' bytes */
static void run_chase(size_t bytes){
  size_t m = bytes / 64, i; size_t *perm = malloc(m * sizeof(size_t));
  char *buf = aligned_alloc(64, bytes); memset(buf, 0, bytes);
  for (i = 0; i < m; i++) perm[i] = i;
  for (i = m-1; i > 0; i--) { size_t j = rnd64() % (i+1); size_t t = perm[i]; perm[i] = perm[j]; perm[j] = t; }
  for (i = 0; i < m; i++) *(size_t*)(buf + perm[i]*64) = perm[(i+1)%m] * 64;
  size_t p = perm[0]*64; long steps = 20000000; int r; double v[REPS];
  for (r = 0; r <= REPS; r++) {
    double t0 = now(); long k; for (k = 0; k < steps; k++) p = *(size_t*)(buf + p); double t1 = now();
    if (r > 0) { v[r-1] = (t1-t0)/steps; printf("memoria,aleatorio,%zu,%d,%.2f,0,0,%zu\n", bytes, r, v[r-1], p); }
  }
  free(buf); free(perm);
}
int main(void){
  puts("tipo,orden,n,rep,ns_busqueda,nodos_por_busqueda,ns_por_nodo,bytes_estructura");
  size_t b; for (b = 16384; b <= (size_t)256 << 20; b *= 4) run_chase(b);
  long ns[] = {10000, 30000, 100000, 300000, 1000000, 3000000}; int k;
  for (k = 0; k < 6; k++) { run_sl(1, ns[k]); run_sl(0, ns[k]); fprintf(stderr, "n=%ld listo\n", ns[k]); }
  return 0;
}
