/* Golden reference model for nl_state_engine.
 *
 *   S' = PERM(S) xor NL(S)        output bit i of PERM(S) is input bit PERM[i]
 *
 *   NL(S)[0]  = (S[5] & S[11]) ^ CUBIC ^ 1     CUBIC = S[2] & S[9] & S[17]
 *   NL(S)[7]  = (S[13] & S[21])
 *   NL(S)[19] = (S[3] & S[28])
 *   all other NL bits are 0
 *
 * degree 3 keeps CUBIC, degree 2 drops it. Nothing else differs.
 *
 * build : gcc -O3 -o nl_state_model nl_state_model.c
 * usage : nl_state_model <seed_hex> <steps> [degree]   degree is 3 or 2, default 3
 *         prints one state per line
 */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

#define NBITS 34
#define MASK  ((1ULL << NBITS) - 1ULL)

static const int PERM[NBITS] = {22,25,33,26,8,0,1,27,7,16,5,9,4,20,18,2,19,
                                6,21,13,31,10,12,15,11,24,17,23,32,28,14,29,30,3};

uint64_t nl_next(uint64_t s, int degree)
{
    uint64_t p = 0;
    for (int i = 0; i < NBITS; i++)
        p |= ((s >> PERM[i]) & 1ULL) << i;

    uint64_t cubic = (degree >= 3)
                   ? (((s >> 2) & 1ULL) & ((s >> 9) & 1ULL) & ((s >> 17) & 1ULL))
                   : 0ULL;
    uint64_t t0  = (((s >>  5) & 1ULL) & ((s >> 11) & 1ULL)) ^ cubic ^ 1ULL;
    uint64_t t7  = ((s >> 13) & 1ULL) & ((s >> 21) & 1ULL);
    uint64_t t19 = ((s >>  3) & 1ULL) & ((s >> 28) & 1ULL);

    p ^= (t0 << 0) | (t7 << 7) | (t19 << 19);
    return p & MASK;
}

int main(int argc, char **argv)
{
    if (argc != 3 && argc != 4) {
        fprintf(stderr, "usage: %s <seed_hex> <steps> [degree]\n", argv[0]);
        return 1;
    }
    uint64_t s  = strtoull(argv[1], NULL, 16) & MASK;
    long n      = strtol(argv[2], NULL, 10);
    int degree  = (argc == 4) ? atoi(argv[3]) : 3;

    for (long i = 0; i < n; i++) {
        s = nl_next(s, degree);
        printf("%09llx\n", (unsigned long long)s);
    }
    return 0;
}
