/*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 */
/*
 * devdump: the oracle for RoffDev (PLAN.md, Phase 5.1). It is built, on
 * Fedora only, from upstream's troff/troff.d/makedev.c, #included whole,
 * and prints what readdesc and readfont make of a device's tables, in
 * the form test/RoffDevDumpTest.Mod prints RoffDev's, so the two can be
 * compared:
 *
 *	devdump DESC [N...]	the device, and each font in it, with
 *				those at positions N (from 1) in full
 *	devdump -f DESC FILE...	the device, then readfont(FILE, dev, 1)
 *				for each FILE, in full
 *
 * Messages are printed as troff prints them with no input open:
 * "devdump: " and the message and a newline.
 *
 * Widths, kerns, codes, nwfont and fitab are printed & 0377, as troff
 * reads them; RoffDev keeps them whole (PLAN.md, Phase 5.1, #1b), so
 * the two agree where every value is below 256.
 *
 * Build (tools/mkdevdump does this): cc -O2 -w -I$SRC/include
 * -I$SRC/troff/troff.d -o devdump devdump.c, with $SRC upstream's source.
 */

#include <stdarg.h>
#include <stdio.h>

void errprint(const char *, ...);

#include "makedev.c"

void
errprint(const char *fmt, ...)
{
	va_list ap;

	fflush(stdout);
	fprintf(stderr, "devdump: ");
	va_start(ap, fmt);
	vfprintf(stderr, fmt, ap);
	va_end(ap);
	fprintf(stderr, "\n");
}

static unsigned	hash;

static void
mix(unsigned v)
{
	hash = hash * 31 + v;
}

static struct dev	d;
static int	*dsizes;
static short	*dchtab;
static char	*dchname;
static int	nnames;		/* names in the charset, less the terminator */

static void
printdev(const char *name, char *p)
{
	int	i;
	const char *s;

	memcpy(&d, p, sizeof d);
	p += sizeof d;
	dsizes = (int *)p;
	p += sizeof *dsizes * (d.nsizes + 1);
	dchtab = (short *)p;
	p += sizeof *dchtab * d.nchtab;
	dchname = p;
	nnames = d.nchtab > 0 ? d.nchtab - 1 : 0;
	printf("device %s\n", name);
	printf("res %d\nhor %d\nvert %d\nunitwidth %d\nnfonts %d\n"
	    "sizescale %d\nanysize %d\nallpunct %d\nafmfonts %d\n"
	    "paperwidth %d\npaperlength %d\nbiggestfont %d\nspare2 %d\n"
	    "lc_ctype %d\nencoding %d\n",
	    d.res, d.hor, d.vert, d.unitwidth, d.nfonts, d.sizescale,
	    d.anysize, d.allpunct, d.afmfonts, d.paperwidth, d.paperlength,
	    d.biggestfont, d.spare2, d.lc_ctype, d.encoding);
	printf("sizes %d:", d.nsizes);
	for (i = 0; i < d.nsizes; i++)
		printf(" %d", dsizes[i]);
	printf("\n");
	hash = 0;
	for (i = 0; i < nnames; i++) {
		for (s = &dchname[dchtab[i]]; *s; s++)
			mix(*s & 0377);
		mix(0);
	}
	printf("charset %d hash %u\n", nnames, hash);
}

/* prints the font at p, in full if full; gives the byte after it */
static char *
printfont(const char *what, char *p, int full)
{
	struct Font	f;
	char	*w, *k, *c, *fi;
	int	nw, i, j;
	unsigned	hw, hk, hc, hf;

	memcpy(&f, p, sizeof f);
	nw = f.nwfont & BYTEMASK;
	w = p + sizeof f;
	k = w + nw;
	c = k + nw;
	fi = c + nw;
	printf("font %s\n", what);
	printf("name %s\nintname %s\nspecial %d\nligatures %d\nnwfont %d\n",
	    f.namefont, f.intname, f.specfont, f.ligfont, nw);
	hash = 0;
	for (i = 0; i < nw; i++)
		mix(w[i] & 0377);
	hw = hash;
	hash = 0;
	for (i = 0; i < nw; i++)
		mix(k[i] & 0377);
	hk = hash;
	hash = 0;
	for (i = 0; i < nw; i++)
		mix(c[i] & 0377);
	hc = hash;
	hash = 0;
	for (i = 0; i < 128 - 32 + nnames; i++)
		mix(fi[i] & 0377);
	hf = hash;
	printf("hash %u %u %u %u\n", hw, hk, hc, hf);
	if (full) {
		for (i = 0; i < nw; i++)
			printf("width %d %d %d %d\n", i, w[i] & 0377,
			    k[i] & 0377, c[i] & 0377);
		for (i = 0; i < 128 - 32 + nnames; i++) {
			if ((j = fi[i] & 0377) == 0)
				continue;
			if (i < 128 - 32)
				printf("fitab %c %d\n", i + 32, j);
			else
				printf("fitab %s %d\n",
				    &dchname[dchtab[i - (128 - 32)]], j);
		}
	}
	return fi + d.nchtab + 128 - 32;
}

int
main(int argc, char **argv)
{
	char	*p, *q;
	int	i, j, full, single;

	single = argc > 1 && strcmp(argv[1], "-f") == 0;
	if (argc < 2 + single) {
		fprintf(stderr, "usage: devdump DESC [N...]\n"
		    "       devdump -f DESC FILE...\n");
		return 2;
	}
	if ((p = readdesc(argv[1 + single])) == NULL) {
		printf("readdesc failed\n");
		return 0;
	}
	printdev(argv[1 + single], p);
	if (single) {
		for (i = 3; i < argc; i++) {
			fflush(stdout);
			if ((q = readfont(argv[i], &d, 1)) == NULL)
				printf("readfont %s failed\n", argv[i]);
			else
				printfont(argv[i], q, 1);
		}
		return 0;
	}
	q = p + sizeof d + sizeof *dsizes * (d.nsizes + 1) +
	    sizeof *dchtab * d.nchtab + d.lchname;
	for (i = 0; i < d.nfonts; i++) {
		char	pos[16];
		struct Font	f;

		memcpy(&f, q, sizeof f);
		full = 0;
		for (j = 2; j < argc; j++)
			if (atoi(argv[j]) == i + 1)
				full = 1;
		snprintf(pos, sizeof pos, "%d", i + 1);
		q = printfont(pos, q, full);
	}
	return 0;
}
