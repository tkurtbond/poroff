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
 * ditdump: the oracle for RoffDitroff (PLAN.md, Phase 6.1). It is
 * built, on Fedora only, by tools/mkditdump, around conv, which
 * mkditdump takes unchanged from upstream's
 * troff/troff.d/dpost.d/dpost.c (but for "wordspace++", made a call
 * here so it can be seen) into conv.c, and devcntrl into devcntrl.c
 * (but for a call to t_res after "x res" is read, and one to t_X before
 * "x X" is acted on, and PS's and PSSetup's copying the text out, which
 * t_X prints instead), and sget, taken from misc.c.
 * Everything conv calls to act on a command is replaced here by a
 * function that prints what it was given, in the form
 * test/RoffDitroffDumpTest.Mod prints RoffDitroff's commands, so the
 * two can be compared:
 *
 *	ditdump FILE
 *
 * error prints as misc.c's does, without the byte and page, which
 * conv doesn't set, and with "ditdump" for the program's name; a FATAL
 * error ends ditdump with status 1.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include "asciitype.h"

#define	FATAL	1
#define	NON_FATAL	0

int	size = 1;
static float	fractsize = 0;
static int	subfont = 0;
static float	horscale = 1.0;
static float	lasthorscale = 1.0;
static int	lastsize = -1;
static float	lastfractsize = -1;
int	hpos = 0;
int	vpos = 0;
long	lineno = 0;
FILE	*tf;

#define	FRACTSIZE	-23

static void
error(int kind, const char *mesg, ...)
{
	va_list ap;

	fflush(stdout);
	fprintf(stderr, "ditdump: ");
	va_start(ap, mesg);
	vfprintf(stderr, mesg, ap);
	va_end(ap);
	if (lineno > 0)
		fprintf(stderr, " (line %ld)", lineno);
	putc('\n', stderr);
	if (kind == FATAL)
		exit(1);
}

/* misc.c's sget, taken by mkditdump */
#include "sget.c"

static void redirect(int pg) { (void)pg; }
static void endtext(void) { }
static void getdraw(void) { }
static void t_sf(int force) { (void)force; }
static void done(void) { }

static void hmot(int n) { printf("hmot %d\n", n); }
static void hgoto(int n) { printf("hgoto %d\n", n); }
static void vmot(int n) { printf("vmot %d\n", n); }
static void vgoto(int n) { printf("vgoto %d\n", n); }
static void put1(int c) { printf("put1 %d\n", c); }
static void put1s(char *s) { printf("put1s %s\n", s); }
static void oput(int c) { printf("oput %d\n", c); }
static void t_page(int pg) { printf("page %d\n", pg); }
static void t_newline(void) { printf("newline\n"); }
static void t_wordspace(void) { printf("wordspace\n"); }
static int t_size(int n) { return n; }
static int t_font(char *s) { return atoi(s); }

static void
setsize(int n, float f)
{
	printf("setsize %d %.3f\n", n, f);
}

static void setfont(int n) { printf("setfont %d\n", n); }

static void drawline(int dx, int dy) { printf("Dl %d %d\n", dx, dy); }
static void drawcirc(int d, int c) { printf("D%c %d\n", c, d); }
static void
drawellip(int a, int b, int c)
{
	printf("D%c %d %d\n", c, a, b);
}
static void
drawarc(int a, int b, int c, int d, int e)
{
	printf("D%c %d %d %d %d\n", e, a, b, c, d);
}
/*
 * drawspline's reading (draw.c): "%d %d" pairs to the first that fails.
 * It reads them 97 at a time, drawing each batch before the next, but
 * reads them all, as here.
 */
static void
drawspline(FILE *fp, int flag)
{
	int x, y;

	printf("D%c", flag == 1 ? 'q' : '~');
	while (fscanf(fp, "%d %d", &x, &y) == 2)
		printf(" %d %d", x, y);
	putchar('\n');
}

/* What devcntrl calls */
#define	FALSE	0
#define	TRUE	1
static char	devname[20] = "";
static char	*realdev = "post";
static struct { int afmfonts; } dev;
static int	res;
static int	tracked;
static int	linkborderstyle, ulinkborderstyle;
static int	trimat, bleedat, cropat;

static void
n_strcpy(char *d, const char *s, size_t n)
{
	snprintf(d, n, "%s", s);
}

static void t_init(void) { printf("init\n"); }
static void getdevmap(void) { printf("T %s\n", devname); }
static void t_trailer(void) { printf("trailer\n"); }
static void t_reset(int c) { printf("reset %c\n", c); }
static void t_res(void) { printf("res %d\n", res); }
static char *mapdevfont(char *s) { return s; }
static void
loadfont(int n, char *s, char *file, int x, int flag)
{
	(void)x;
	printf("font %d %s %s %d\n", n, s, file, flag);
}
static void
t_charht(int n, float f)
{
	printf("charht %d %.3f\n", n, f);
}
static void t_slant(int n) { printf("slant %d\n", n); }

/*
 * x X's name and text, the text's newlines as \n; InlinePicture's are
 * left to inlinepic, which may find them wrong
 */
static void
t_X(char *name, char *buf)
{
	if (strcmp(name, "InlinePicture") == 0)
		return;
	printf("X %s|", name);
	for (; *buf; buf++)
		if (*buf == '\n')
			printf("\\n");
		else
			putchar(*buf);
	putchar('\n');
}

/*
 * pictures.c's inlinepic, without the file it copies the picture to:
 * it prints the file, the size, and each byte it copies, as a number.
 */
static void
inlinepic(FILE *fp, char *buf)
{
	char name[4096];
	long total, i;

	if (sscanf(buf, "%s %ld", name, &total) != 2)
		error(FATAL, "in-line picture error");
	printf("picture %s %ld", name, total);
	getc(fp);
	for (i = 0; i < total; i++)
		printf(" %d", getc(fp));
	putchar('\n');
	ungetc('\n', fp);
}

static void picture(char *b) { (void)b; }
static void t_supply(char *b) { (void)b; }
static void t_papersize(char *b) { (void)b; }
static void t_cutat(const char *s, int *p, char *b) { (void)s; (void)p; (void)b; }
static void t_track(char *b) { (void)b; }
static void t_pdfmark(char *b) { (void)b; }
static void t_locale(char *b) { (void)b; }
static void t_anchor(char *b) { (void)b; }
static void t_link(char *b) { (void)b; }
static void t_linkcolor(char *b) { (void)b; }
static void t_linkborder(char *b) { (void)b; }
static int t_linkborderstyle(char *b) { (void)b; return 0; }
static void t_ulink(char *b) { (void)b; }
static void t_ulinkcolor(char *b) { (void)b; }
static void t_ulinkborder(char *b) { (void)b; }
static void sethorscale(char *b) { (void)b; }
static void beginpath(char *b, int f) { (void)b; (void)f; }
static void drawpath(char *b, int f) { (void)b; (void)f; }
static void newbaseline(char *b) { (void)b; }
static void drawtext(char *b) { (void)b; }
static void settext(char *b) { (void)b; }
static void newcolor(char *b) { (void)b; }
static void setcolor(void) { }
static void xymove(int x, int y) { (void)x; (void)y; }

#include "devcntrl.c"
#include "conv.c"

int
main(int argc, char **argv)
{
	FILE *fp;

	if (argc != 2) {
		fprintf(stderr, "usage: ditdump FILE\n");
		return 2;
	}
	if ((fp = fopen(argv[1], "r")) == NULL) {
		perror(argv[1]);
		return 2;
	}
	tf = stdout;
	conv(fp);
	return 0;
}
