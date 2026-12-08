/*
 * tchardump: the C oracle for TroffChars (test/TroffCharsTest.Mod).
 * It applies heirloom-doctools' tdef.h's tchar macros, as they are,
 * to pseudo-random words (xorshift64, shaped so that the codes and
 * flags the predicates test come up often), prints the first 300 in
 * full and then a checksum over a million. TroffCharsTest makes the
 * same words and prints the same. Built and run by tools/mktchardump.
 *
 * Part of poroff's tests. It includes tdef.h, which is CDDL (see that
 * file's header); the rest is BSD 3-Clause (LICENSE).
 */

#include <stdio.h>
#include <stdint.h>
#include "tdef.h"

int	xflag;		/* sabsmot's: 0, so moflo is never called */

static int
moflo(int n)
{
	(void)n;
	return 0;
}

static uint64_t	x = 88172645463325252ULL;

static uint64_t
next(void)
{
	x ^= x << 13;
	x ^= x >> 7;
	x ^= x << 17;
	return x;
}

static uint64_t	h;

static void
sum(uint64_t v)
{
	h = (h << 7 | h >> 57) ^ v;
}

static const int	codes[] = { FILLER, '\n', XFUNC, 0, 0200, 0x1FFFFF, 0177, ' ' };

static void
one(int print)
{
	uint64_t	r = next();
	tchar	w = (tchar)next(), t;
	int	n;
	char	fl[20];
	uint64_t	v[12];
	int	i;

	switch (r & 7) {
	case 1:	w = (w & ~0x3FFFFFLL) | (tchar)(r >> 8 & 0177); break;
	case 2:	w = (w & ~0x3FFFFFLL) | codes[r >> 8 & 7]; break;
	case 3:	w |= ZBIT; break;
	case 4:	w &= ~(ZBIT | MOT); break;
	case 5:	w = (w & ~0x3FFFFFLL) | (tchar)(r >> 8 & 0x1FFFFF) | MOT; break;
	case 6:	w &= 0377; break;
	case 7:	w = (w & ~(0x3FFFFFLL | MOT)) | TAILBIT | '\n'; break;
	}
	n = (int)(r >> 20 & 0x0FFFFFFF);
	fl[0] = '0' + !!ismot(w);
	fl[1] = '0' + !!isvmot(w);
	fl[2] = '0' + !!isnmot(w);
	fl[3] = '0' + !!iszbit(w);
	fl[4] = '0' + !!isblbit(w);
	fl[5] = '0' + !!iscopy(w);
	fl[6] = '0' + !!isadjspc(w);
	fl[7] = '0' + !!isadjmot(w);
	fl[8] = '0' + !!istrans(w);
	fl[9] = '0' + !!islig(w);
	fl[10] = '0' + !!istail(w);
	fl[11] = '0' + !!issentsp(w);
	fl[12] = '0' + !!isdi(w);
	fl[13] = '0' + !!ischar(w);
	fl[14] = '0' + !!isxfunc(w, 6);
	fl[15] = 0;
	v[0] = (uint64_t)w;
	v[1] = sbits(w);
	v[2] = fbits(w);
	v[3] = sfbits(w);
	v[4] = cbits(w);
	v[5] = absmot(w);
	t = w; setsbits(t, r >> 16 & 0xFFFFFF); v[6] = (uint64_t)t;
	t = w; setfbits(t, r >> 40 & 0777); v[7] = (uint64_t)t;
	t = w; setsfbits(t, r >> 20 & 0x7FFFFFFF); v[8] = (uint64_t)t;
	t = w; setcbits(t, r >> 3 & 0x3FFFFF); v[9] = (uint64_t)t;
	v[10] = (uint64_t)sabsmot(n);
	v[11] = 0;
	for (i = 0; i < 15; i++)
		v[11] = v[11] << 1 | (fl[i] - '0');
	for (i = 0; i < 12; i++)
		sum(v[i]);
	if (print)
		printf("%016llx %llu %llu %llu %llu %s %llu %016llx %016llx "
			"%016llx %016llx %d %016llx\n",
			(unsigned long long)v[0], (unsigned long long)v[1],
			(unsigned long long)v[2], (unsigned long long)v[3],
			(unsigned long long)v[4], fl, (unsigned long long)v[5],
			(unsigned long long)v[6], (unsigned long long)v[7],
			(unsigned long long)v[8], (unsigned long long)v[9],
			n, (unsigned long long)v[10]);
}

int
main(void)
{
	long	i;

	for (i = 0; i < 1000000; i++)
		one(i < 300);
	printf("checksum %016llx\n", (unsigned long long)h);
	return 0;
}
