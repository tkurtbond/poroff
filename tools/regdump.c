/*
 * regdump: the C oracle for TroffRegs (test/TroffRegsTest.Mod). It
 * runs heirloom-doctools' troff/n4.c's register table (_grownumtab,
 * nrehash, nunhash, findr1, _findr, usedr, clrnr) and its formats
 * (fnumb, decml, roman, roman0, abc, abc0, wrc), and ni.c's
 * initnumtab, as they are (tools/mkregdump cuts them out into regs.c),
 * over fixed and pseudo-random (xorshift64) operations and numbers,
 * printing what each gives (fnumb through pfnumb, below, which makes
 * the differences the user chose). TroffRegsTest does the same through
 * TroffRegs and prints the same.
 *
 * Part of poroff's tests. It includes code from n4.c, ni.c and tdef.h,
 * which are CDDL (see their headers); the rest is BSD 3-Clause
 * (LICENSE).
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <limits.h>
#include <stddef.h>
#include <setjmp.h>
#include "tdef.h"
#include "ext.h"

struct s	*frame, *stk;
int	nform;
tchar	nrbits;
static struct s	top, la, lb;	/* no macro, and two macros' frames */

struct s *
macframe(void)
{
	return frame;
}

void
errprint(const char *s, ...)
{
	printf("errprint %s\n", s);
}

void
done2(int x)
{
	printf("done2 %d\n", x);
	exit(1);
}

const char *
macname(int rq)
{
	(void)rq;
	return "?";
}

#include "regs.c"

static uint64_t	x = 88172645463325252ULL;

static uint64_t
next(void)
{
	x ^= x << 13;
	x ^= x >> 7;
	x ^= x << 17;
	return x;
}

static char	out[4000];
static size_t	linen;
static unsigned long	h;

static void
add(const char *s)
{
	size_t	n = strlen(s);

	memcpy(out + linen, s, n);
	linen += n;
}

static void
addn(long long n)
{
	char	b[30];

	snprintf(b, sizeof b, "%lld", n);
	add(b);
}

/* ends a line: into the checksum, and out if print */
static void
end(int print)
{
	size_t	i;

	for (i = 0; i < linen; i++)
		h = (h * 31 + (unsigned char)out[i]) & 0xffffffff;
	out[linen] = 0;
	if (print)
		puts(out);
	linen = 0;
}

/* p: "-", or the table it is in, g (global), l or m, and its slot */
static void
ref(struct numtab *p)
{
	if (p == NULL)
		add(" -");
	else if (p >= numtab && p < &numtab[NN]) {
		add(" g");
		addn(p - numtab);
	} else if (p >= la.numtab && p < &la.numtab[la.NN]) {
		add(" l");
		addn(p - la.numtab);
	} else if (p >= lb.numtab && p < &lb.numtab[lb.NN]) {
		add(" m");
		addn(p - lb.numtab);
	} else
		add(" ?");
}

static int	names[48];

static void
table(void)
{
	int	i, k, n, op, ro, a, f;
	uint64_t	r;
	struct numtab	*p, *q, **t;

	for (i = 0; i < 25; i++)
		names[i] = PAIR('a' + i % 5, 'a' + i / 5);
	for (i = 25; i < 40; i++)
		names[i] = 0200000 + (i - 25) * 128;
	names[40] = PAIR('%', 0);
	names[41] = PAIR('n', 'l');
	names[42] = PAIR('$', '$');
	names[43] = PAIR('c', '.');
	names[44] = 0;
	names[45] = -2;
	names[46] = PAIR('a', 0);
	names[47] = 0200000 + 1;
	for (i = 0; i < 20000; i++) {
		r = next();
		op = (int)(r % 10);
		n = names[(r >> 8) % 48];
		addn(i);
		add(" op");
		addn(op);
		add(" ");
		addn(n);
		switch (op) {
		case 0: case 1: case 2:
			ref(findr(n));
			break;
		case 3:
			ref(usedr(n));
			break;
		case 4:
			a = (int)((r >> 16) % 3);
			f = (int)((r >> 20) % 3) - 1;
			p = _findr(n, 0, a, f, &ro);
			ref(p);
			add(" ");
			addn(ro);
			break;
		case 5:	/* as caserr removes one */
			p = _usedr(n, 0, NULL);
			ref(p);
			if (p) {
				nunhash(p);
				if (p->nlink > 0)
					p->nlink--;
				if (p->nlink == 0)
					clrnr(p);
				else
					p->r = -1;
			}
			break;
		case 6:	/* an alias, in the table of what it names: aln is
			   a place in that table */
			/* findr may move the tables: q is found again by place */
			q = findr(names[(r >> 16) % 48]);
			ref(q);
			t = q == NULL ? NULL : q >= numtab && q < &numtab[NN] ?
				&numtab : q >= la.numtab && q < &la.numtab[la.NN] ?
				&la.numtab : &lb.numtab;
			k = t ? (int)(q - *t) : -1;
			p = findr(n);
			ref(p);
			if (t && p && p >= *t && p < *t + (t == &numtab ? NN :
					t == &la.numtab ? la.NN : lb.NN) &&
					p != &(*t)[k]) {
				q = &(*t)[k];
				p->aln = k + 1;
				q->nlink += q->nlink ? 1 : 2;
			}
			break;
		case 7:	/* an alias of a built-in */
			p = findr(n);
			ref(p);
			if (p)
				p->aln = -1 - (int)((r >> 16) % 5);
			break;
		case 8:
			k = (int)((r >> 16) % 3);
			frame = k == 0 ? &top : k == 1 ? &la : &lb;
			add(" ");
			addn(k);
			break;
		case 9:	/* a register made by a macro (local, if one is
			   being read) */
			p = _findr(n, 0, 1, 1, &ro);
			ref(p);
			break;
		}
		add(" ");
		addn(NN);
		add(" ");
		addn(la.NN);
		add(" ");
		addn(lb.NN);
		add(" ");
		addn(NN - regcnt);
		end(i < 400);
	}
	printf("table checksum %lu\n", h);
}

static int
unlimited(tchar c)
{
	char	b[30];

	if ((c & ~(tchar)0177) == 0 && c > ' ' && c < 0177) {
		b[0] = (char)c;
		b[1] = 0;
	} else
		snprintf(b, sizeof b, "<%llx>", (unsigned long long)c);
	add(b);
	return 1;
}

/*
 * poroff's fnumb: the C's, but for the two differences the user chose
 * on 2026-12-07 (docs/user/differences.md). A roman numeral of 40000
 * or more, where the C runs out of letters, is put in decimal with
 * groff's error (#1c), on standard error as the port's is; and the
 * most negative int, whose -i overflows in the C, is put as it is
 * (#2b).
 */
static int
pfnumb(int i, int (*f)(tchar))
{
	int	j;

	if ((nform == 'i' || nform == 'I') && (i >= 40000 || i <= -40000)) {
		fprintf(stderr, "troff: register value %d is beyond range "
			"representable in '%c' format\n", i, nform);
		nform = 0;
	}
	if (i != INT_MIN)
		return fnumb(i, f);
	j = (*f)('-' | nrbits);
	switch (nform) {
	case 'a':
	case 'A':
		return j + abc0(INT_MAX, f);
	default:	/* 2147483648, in at least nform digits */
		nform--;
		j += decml(214748364, f);
		return j + (*f)('8' | nrbits);
	}
}

static void
format(int v, int form, tchar bits, int print)
{
	int	n;
	tchar	*tp;

	addn(v);
	add(" ");
	addn(form);
	add(" ");
	addn((long long)bits);
	add(" ");
	nform = form;
	nrbits = bits;
	n = pfnumb(v, unlimited);
	add(" ");
	addn(n);
	add(" ");
	numbufp = numbuf;
	nrbits = bits;
	nform = form;
	n = pfnumb(v, wrc);
	*numbufp = 0;
	addn(n);
	for (tp = numbuf; *tp; tp++) {
		add(" ");
		addn((long long)*tp);
	}
	end(print);
}

static void
formats(void)
{
	static const int	forms[] = {
		0, 1, 2, 3, 5, 16, 20, '1', 'i', 'I', 'a', 'A', 'b'
	};
	static const int	values[] = {
		0, 1, -1, 9, 10, 26, 27, 52, 53, 702, 703, 4, 5, 8, 14, 40, 49,
		90, 99, 400, 900, 1999, 3999, 4000, 9999, 10000, 39999, -39999,
		123456789, 2147483647, -2147483647, 1000000000, 40000, 49999,
		50000, 99999, 100000, -100000, INT_MIN
	};
	static const tchar	bitses[] = {
		0, (tchar)5 << 22 | (tchar)3 << 32, (tchar)1 << 63
	};
	int	i, j, k, v, form;
	uint64_t	r;

	h = 0;
	for (i = 0; i < (int)(sizeof values / sizeof *values); i++)
		for (j = 0; j < (int)(sizeof forms / sizeof *forms); j++) {
			v = values[i];
			for (k = 0; k < 3; k++)
				format(v, forms[j], bitses[k], k == 0 ||
					(i < 3 && j < 3));
		}
	for (i = 0; i < 100000; i++) {
		r = next();
		form = forms[r % 13];
		v = (int)(r >> 16);
		if (form == 'i' || form == 'I')
			v %= 40000;
		else if (r >> 60 & 1)
			v %= 1000;
		format(v, form, bitses[(r >> 8) % 3], 0);
	}
	printf("formats checksum %lu\n", h);
}

int
main(void)
{
	stk = frame = &top;
	grownumtab();
	table();
	formats();
	return 0;
}
