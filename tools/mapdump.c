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
 * mapdump: the oracle for RoffUnimap and RoffFontMap (PLAN.md, Phase
 * 5.4). It is built, on Fedora only, by tools/mkmapdump, with upstream's
 * troff/troff.d/unimap.c, troff/troff.d/fontmap.c and stuff/bst/bst.c,
 * and prints what they make, in the form test/RoffUnimapDumpTest.Mod and
 * test/RoffFontMapDumpTest.Mod print the modules', so the two can be
 * compared:
 *
 *	mapdump -u		each code's names, after uninit and after
 *				unadd; the table's entries, and the code
 *				tr2un's search finds for each one's name
 *	mapdump -m FILE NAME...	FILE read as a font map (rdftmap), then
 *				what mapft makes of each NAME; rdftmap's
 *				messages and exit status as the C's
 *
 * Its messages begin "mapdump: ", as the tests' do.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "unimap.h"
#include "fontmap.h"

char *progname = "mapdump";

/* tr2un's search of rawunimap, t6.c */
static int
code(const char *name)
{
	int c;

	for (c = 0; rawunimap[c].psc; c++)
		if (strcmp(rawunimap[c].psc, name) == 0)
			return rawunimap[c].code;
	return -1;
}

static void
names(int c)
{
	struct unimap *u;

	if (unimap[c >> 8] == NULL || unimap[c >> 8][c & 0377] == NULL)
		return;
	printf("%04X", c);
	for (u = unimap[c >> 8][c & 0377]; u; u = u->next)
		printf(" %s", u->u.psc);
	printf("\n");
}

static void
allnames(void)
{
	int c;

	for (c = 0; c <= 0xFFFF; c++)
		names(c);
}

int
main(int argc, char **argv)
{
	static const char *others[] = {
		"", "nosuch", "Mu", "uni00B5", "a", "exclamdown.sc", NULL
	};
	int i;

	if (argc == 2 && strcmp(argv[1], "-u") == 0) {
		uninit();
		printf("names\n");
		allnames();
		printf("table\n");
		for (i = 0; rawunimap[i].psc; i++)
			printf("%d %04X %s %d\n", i, rawunimap[i].code,
			    rawunimap[i].psc, code(rawunimap[i].psc));
		printf("others\n");
		for (i = 0; others[i]; i++)
			printf("\"%s\" %d\n", others[i], code(others[i]));
		/* troff's \[uniXXXX] fallback, and names after the table's */
		unadd(0x00B5, NULL);
		unadd(0x0100, NULL);
		unadd(0x0000, NULL);
		unadd(0xFFFF, NULL);
		unadd(0x0041, "Aalt");
		unadd(0x0041, "Aswash");
		unadd(0x00A2, NULL);
		printf("added\n");
		names(0x0000);
		names(0x0041);
		names(0x00A2);
		names(0x00B5);
		names(0x0100);
		names(0x0101);
		names(0xFFFF);
		printf("uni00B5 %d\n", code("uni00B5"));
		return 0;
	}
	if (argc >= 3 && strcmp(argv[1], "-m") == 0) {
		rdftmap(argv[2]);
		printf("map %s\n", argv[2]);
		for (i = 3; i < argc; i++)
			printf("%s %s\n", argv[i], mapft(argv[i]));
		return 0;
	}
	fprintf(stderr, "usage: mapdump -u | -m FILE NAME...\n");
	return 2;
}
