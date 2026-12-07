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
 * built, on atla only, by tools/mkditdump, around conv, which
 * mkditdump takes unchanged from upstream's
 * troff/troff.d/dpost.d/dpost.c (but for "wordspace++", made a call
 * here so it can be seen) into conv.c, and sget, taken from misc.c.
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

/* The device controls: chunk 3; for now, skipped to the line's end */
static void
devcntrl(FILE *fp)
{
	int c;

	while ((c = getc(fp)) != '\n' && c != EOF)
		;
}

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
