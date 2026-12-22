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
 * afmdump: the oracle for RoffAfm (PLAN.md, Phase 5.2). It is built, on
 * Fedora only, from upstream's troff/troff.d/afm.c, #included whole, once
 * as troff builds it and once with -DDPOST as dpost does, and linked
 * with upstream's makedev.c for readdesc. It prints what afmget makes of
 * AFM files, in the form test/RoffAfmDumpTest.Mod prints RoffAfm's:
 *
 *	afmdump DESC [-s SPEC] [-f] FILE ...
 *
 * reads the device DESC, then each FILE in turn in the one process (so
 * troff's ps2cc table is shared by them all, as in troff), with the
 * spec SPEC given before it (0 if none), printed in full if -f is given
 * before it, else as a count of lines and a hash of them.
 *
 * Messages are printed as troff prints them with no input open:
 * "afmdump: " and the message and a newline.
 *
 * nwfont is printed as the C keeps it, at most 255; RoffAfm keeps it
 * whole (PLAN.md, Phase 5.2, #1b), and the test prints it so capped.
 *
 * Built with -DOTF, it is the oracle for RoffOtf too (Phase 5.3):
 * upstream's otf.c is #included in place of the stub otfget, so
 * OpenType and TrueType files are read as troff and dpost read them,
 * and for those it prints more: the font's type, and in troff's build
 * the substitution features and the Unicode tables (unitab, unimap).
 * The otf.c and afm.c it includes are copies with the differences the
 * user agreed to (tools/afmdump.patch), so the rest compares exactly.
 *
 * Build (tools/mkafmdump does this): cc -O2 -w -I$SRC/include
 * -I$SRC/troff/troff.d [-DDPOST] [-DOTF] -o afmdump afmdump.c
 * makedev.o, with $SRC upstream's source and makedev.o built from its
 * makedev.c, and for -DOTF -IDIR first, DIR holding the patched copies.
 */

#include <stdarg.h>
#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>

void errprint(const char *, ...);

#include "afm.c"

void	*readdesc(const char *);

struct dev	dev;
char	*chname;
short	*chtab;
int	nchtab;
#ifndef	OTF
unsigned short	unitsPerEm;	/* otf.c's, if it is included */
#endif

/* for makefont, which isn't called */
unsigned short	**fitab;
int	**fontab;
char	**kerntab;
unsigned short	**codetab;
struct Font	**fontbase;
int	NCHARS;

#ifndef	DPOST
/* troff's, from t6.c */
int	psmaxcode;

#define	psnprime	1021

static struct psnnode {
	struct psnnode	*next;
	const char	*name;
	int	code;
} **psntable;

int
ps2cc(const char *name)
{
	struct psnnode	*pp;
	unsigned	h;

	if (psntable == NULL)
		psntable = calloc(psnprime, sizeof *psntable);
	h = pjw(name) % psnprime;
	for (pp = psntable[h]; pp; pp = pp->next)
		if (strcmp(name, pp->name) == 0)
			return pp->code;
	pp = calloc(1, sizeof *pp);
	pp->name = strdup(name);
	pp->next = psntable[h];
	psntable[h] = pp;
	return pp->code = ++psmaxcode;
}
#endif	/* !DPOST */

#ifdef	OTF
void
verrprint(const char *fmt, va_list ap)
{
	fflush(stdout);
	fprintf(stderr, "afmdump: ");
	vfprintf(stderr, fmt, ap);
	fprintf(stderr, "\n");
}

#include "otf.c"
#else	/* !OTF */
int
otfget(struct afmtab *a, char *contents, size_t size)
{
	errprint("%s is OpenType or TrueType", a->path);
	return -1;
}
#endif	/* !OTF */

void
errprint(const char *fmt, ...)
{
	va_list ap;

	fflush(stdout);
	fprintf(stderr, "afmdump: ");
	va_start(ap, fmt);
	vfprintf(stderr, fmt, ap);
	va_end(ap);
	fprintf(stderr, "\n");
}

static int	full;
static unsigned	hash;
static long	lines;

/* prints a line, or adds it to the hash */
static void
line(const char *fmt, ...)
{
	char	buf[1024];
	const char	*s;
	va_list ap;

	va_start(ap, fmt);
	vsnprintf(buf, sizeof buf, fmt, ap);
	va_end(ap);
	if (full)
		printf("%s\n", buf);
	else {
		for (s = buf; *s; s++)
			hash = hash * 31 + (*s & 0377);
		hash = hash * 31 + '\n';
		lines++;
	}
}

static const char *
code(unsigned c, char *buf)
{
	if (c == NOCODE)
		return "-";
	snprintf(buf, 16, "%u", c);
	return buf;
}

#ifndef	DPOST
static int
cmpint(const void *p, const void *q)
{
	return *(const int *)p - *(const int *)q;
}

/* each pair afmgetkern finds, ch2 in order */
static void
kerns(struct afmtab *a, int ch1)
{
	struct kernpairs	*kp;
	int	*ch2, n = 0, i;

	for (kp = &a->kernpairs[ch1]; kp; kp = kp->next)
		n += kp->cnt;
	if (n == 0)
		return;
	ch2 = malloc(n * sizeof *ch2);
	n = 0;
	for (kp = &a->kernpairs[ch1]; kp; kp = kp->next)
		for (i = 0; i < kp->cnt; i++)
			ch2[n++] = kp->ch2[i];
	qsort(ch2, n, sizeof *ch2, cmpint);
	for (i = 0; i < n; i++)
		if (i == 0 || ch2[i] != ch2[i-1])
			line("kern %d %d %d", ch1, ch2[i],
			    afmgetkern(a, ch1, ch2[i]));
	free(ch2);
}
#endif	/* !DPOST */

#if defined (OTF) && !defined (DPOST)
/* the substitution features, in the order made, and unitab and unimap */
static void
otfextra(struct afmtab *a)
{
	struct unimap	***up, *u;
	char	buf[1024];
	size_t	l;
	int	i, j;

	for (i = 0; a->features && a->features[i]; i++) {
		line("feature %s %d", a->features[i]->name,
		    a->features[i]->npairs);
		for (j = 0; j < a->features[i]->npairs; j++)
			line("subst %d %d", a->features[i]->pairs[j].ch1,
			    a->features[i]->pairs[j].ch2);
	}
	for (i = 0; i < a->nunitab; i++)
		if (a->unitab[i])
			line("unitab %d %d", i, a->unitab[i]);
	if ((up = a->unimap) != NULL)
		for (i = 0; i < 65536; i++) {
			if (up[i>>8] == NULL || up[i>>8][i&0377] == NULL)
				continue;
			l = snprintf(buf, sizeof buf, "unimap %d", i);
			for (u = up[i>>8][i&0377]; u; u = u->next)
				if (l < sizeof buf)
					l += snprintf(&buf[l], sizeof buf - l,
					    " %d", u->u.code);
			line("%s", buf);
		}
}
#endif

static void
dump(const char *path, int spec)
{
	struct afmtab	*a;
	struct namecache	*np;
	struct stat	st;
	char	*contents, b1[16], b2[16], b3[16];
	int	fd, i, sp;

	printf("afm %s\n", path);
	if ((fd = open(path, O_RDONLY)) < 0 || fstat(fd, &st) < 0) {
		printf("can't open\n");
		return;
	}
	contents = malloc(st.st_size + 1);
	if (read(fd, contents, st.st_size) != st.st_size) {
		printf("can't read\n");
		return;
	}
	contents[st.st_size] = 0;
	close(fd);
	a = calloc(1, sizeof *a);
	a->path = strdup(path);
	a->file = strdup(path);
	a->spec = spec;
	fflush(stdout);
	if (afmget(a, contents, st.st_size) < 0) {
		printf("afmget failed\n");
		return;
	}
	hash = 0;
	lines = 0;
	line("fontname %s", a->fontname);
	if (a->type != TYPE_AFM)
		line("type %d", (int)a->type);
	line("spec %d nchars %d fichars %d nwfont %d ligfont %d",
	    (int)a->spec, a->nchars, a->fichars, a->Font.nwfont & 0377,
	    a->Font.ligfont);
	if ((np = afmnamelook(a, "space")) != NULL && np->afpos != 0)
		sp = a->fontab[np->afpos];
	else
		sp = a->fontab[0];
	line("xheight %d capheight %d ascender %d descender %d fixed %d "
	    "space %d", a->xheight, a->capheight, a->ascender, a->descender,
	    a->isFixedPitch, sp);
	for (i = 0; i < a->nchars; i++) {
		if (a->bbtab[i])
			line("char %d %d %d %s %d %d %d %d %s", i, a->fontab[i],
			    a->kerntab[i], code(a->codetab[i], b1),
			    a->bbtab[i][0], a->bbtab[i][1], a->bbtab[i][2],
			    a->bbtab[i][3],
			    a->nametab[i] ? a->nametab[i] : "-");
		else
			line("char %d %d %d %s - %s", i, a->fontab[i],
			    a->kerntab[i], code(a->codetab[i], b1),
			    a->nametab[i] ? a->nametab[i] : "-");
	}
	for (i = 0; i < a->fichars; i++)
		if (a->fitab[i])
			line("fitab %d %d", i, a->fitab[i]);
	for (i = 1; i < a->nchars; i++)
		if (a->nametab[i]) {
			np = afmnamelook(a, a->nametab[i]);
			line("name %s %d %s %s", a->nametab[i], np->afpos,
			    code(np->fival[0], b2), code(np->fival[1], b3));
		}
#ifndef	DPOST
	if (a->kernpairs)
		for (i = 0; i < a->fichars; i++)
			kerns(a, i);
	line("psmaxcode %d", psmaxcode);
#ifdef	OTF
	if (a->type != TYPE_AFM)
		otfextra(a);
#endif
#endif
	if (!full)
		printf("lines %ld hash %u\n", lines, hash);
}

int
main(int argc, char **argv)
{
	char	*p;
	int	i, spec = 0;

	if (argc < 2) {
		fprintf(stderr, "usage: afmdump DESC [-s SPEC] [-f] FILE ...\n");
		return 2;
	}
	if ((p = readdesc(argv[1])) == NULL) {
		printf("readdesc failed\n");
		return 0;
	}
	/* as ptinit (t10.c) and dpost's fontinit take it apart */
	memcpy(&dev, p, sizeof dev);
	p += sizeof dev + sizeof (int) * (dev.nsizes + 1);
	chtab = (short *)p;
	chname = (char *)(chtab + dev.nchtab);
	nchtab = dev.nchtab;
	printf("device %s nchtab %d\n", argv[1], nchtab);
	for (i = 2; i < argc; i++) {
		if (strcmp(argv[i], "-s") == 0 && i + 1 < argc)
			spec = atoi(argv[++i]);
		else if (strcmp(argv[i], "-f") == 0)
			full = 1;
		else {
			dump(argv[i], spec);
			spec = 0;
			full = 0;
		}
	}
	return 0;
}
