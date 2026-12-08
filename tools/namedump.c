/*
 * namedump: the C oracle for TroffNames (test/TroffNamesTest.Mod). It
 * runs heirloom-doctools' troff/n3.c's _pjw, mapget, mapadd, macname
 * and makerq, as they are (tools/mknamedump cuts them out of n3.c into
 * names.c), over fixed names and pseudo-random ones (xorshift64),
 * printing what each gives. TroffNamesTest does the same through
 * TroffNames and prints the same.
 *
 * Part of poroff's tests. It includes code from n3.c and tdef.h, which
 * are CDDL (see their headers); the rest is BSD 3-Clause (LICENSE).
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "tdef.h"

#define	roff_sprintf	snprintf

#include "names.c"

static uint64_t	x = 88172645463325252ULL;

static uint64_t
next(void)
{
	x ^= x << 13;
	x ^= x >> 7;
	x ^= x << 17;
	return x;
}

/* s, with bytes outside ' '..'~' and '\\' as \ooo */
static void
put(const char *s)
{
	for (; *s; s++)
		if (*s >= ' ' && *s <= '~' && *s != '\\')
			putchar(*s);
		else
			printf("\\%03o", *s & 0377);
}

static void
pjw(const char *s)
{
	printf("pjw ");
	put(s);
	printf(" %u\n", _pjw(s));
}

static void
make(const char *s)
{
	printf("make ");
	put(s);
	printf(" %d\n", makerq(s));
}

static void
name(int rq)
{
	printf("name %d ", rq);
	put(macname(rq));
	putchar('\n');
}

static void
find(const char *s)
{
	int	n = mapget(s);

	printf("find ");
	put(s);
	printf(" %d\n", n < hadn ? n : -1);
}

int
main(void)
{
	static const char	*fixed[] = {
		"", "a", "ab", "abc", "de", "xyz", "abcdefghijklmnop",
		"\377\376\375\374\373\372\371\370", "\200", "ELF hash",
		"zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz", NULL
	};
	char	buf[3000];
	unsigned long	h = 0;
	int	i, j, k, n;
	uint64_t	r;

	for (i = 0; fixed[i]; i++)
		pjw(fixed[i]);
	for (i = 1; fixed[i]; i++)
		if (!(fixed[i][0] & 0200))
			make(fixed[i]);
	make("abc");
	make("xyz");
	find("abc");
	find("abd");
	for (i = 0; i < 25; i++)
		printf("gen %d\n", makerq(NULL));
	name(makerq(NULL));
	/* random names from a small alphabet, so that they come again */
	for (i = 0; i < 20000; i++) {
		r = next();
		n = 1 + (int)(r % 6);
		for (j = 0; j < n; j++) {
			r >>= 3;
			buf[j] = "abcdeXY._"[r % 9];
		}
		buf[n] = 0;
		k = makerq(buf);
		h = (h * 31 + (unsigned)k) & 0xffffffff;
		if (i < 200)
			make(buf);
	}
	printf("count %d checksum %lu\n", hadn, h);
	for (i = 0; i < hadn; i += 97)
		name(MAXRQ2 + i);
	name(MAXRQ2 + hadn - 1);
	name(MAXRQ2 + hadn);
	name(0);
	name('a');
	name(PAIR('a', 'b'));
	name(0xffff);
	name(0x8180);
	name(MAXRQ2 - 1);
	name(-1);
	n_strcpy(laststr, "lost", sizeof(laststr));
	name(-1);
	memset(buf, 'q', 2000);
	buf[2000] = 0;
	n_strcpy(laststr, buf, sizeof(laststr));
	printf("last %zu\n", strlen(macname(-1)));
	return 0;
}
