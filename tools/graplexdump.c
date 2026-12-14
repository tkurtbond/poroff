/*
 * graplexdump: the C oracle for GrapLex. It is upstream's grap with
 * its parser (grap.y's yyparse) replaced by the loop below, which
 * reads each graph's tokens through grap's own lexer (grapl.l, made by
 * flex) and input (input.c, for.c, misc.c's lookup), as yyparse would,
 * and prints one line for each: "tok N" and, for the tokens that
 * carry one, the value the lexer set (a string quoted, a number as %g
 * and its 64 bits in hex, a name, an integer). The rest is main.c's
 * and print.c's: the lines outside the graphs copied, .lf lines, the
 * messages, "define pid" and grap.defines read at the first graph.
 * getpid is fixed, so the "pid" definition is the same on every run.
 * tools/mkgraplexdump builds and runs it.
 *
 * Part of poroff's tests: BSD 3-Clause (LICENSE). It is linked with
 * upstream's grap, Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE).
 */

#include <stdio.h>
#include <string.h>
#include "grap.h"
#include "y.tab.h"

YYSTYPE yylval;

extern int yylex(void);

int
getpid(void)
{
	return 4242;
}

static void
pstring(const char *s)
{
	putchar('"');
	for (; *s; s++) {
		if (*s == '\n')
			fputs("\\n", stdout);
		else if (*s == '\t')
			fputs("\\t", stdout);
		else if (*s == '\\' || *s == '"')
			printf("\\%c", *s);
		else
			putchar(*s);
	}
	putchar('"');
}

int
yyparse(void)
{
	int t;
	unsigned long long bits;

	do {
		t = yylex();
		printf("tok %d", t);
		switch (t) {
		case PIC: case GRAPH: case THEN: case ELSE: case DOSTR:
		case STRING:
			putchar(' ');
			pstring(yylval.p);
			break;
		case NUMBER:
			memcpy(&bits, &yylval.f, sizeof bits);
			printf(" %g %016llx", yylval.f, bits);
			break;
		case NAME: case VARNAME: case DEFNAME:
			putchar(' ');
			pstring(yylval.op->name);
			break;
		case LINE: case CIRCLE: case DRAW: case NEW: case PLOT:
		case SIDE: case UP: case DOWN: case ACROSS: case HEIGHT:
		case WIDTH: case RADIUS: case INVIS: case DOT: case DASH:
		case SOLID: case JUST: case SIZE: case FROM: case TO: case BY:
		case AT: case WITH: case IN: case OUT: case OFF: case EOF:
			printf(" %d", yylval.i);
			break;
		default:
			if (t > 0 && t < 256)
				printf(" %d", yylval.i);
		}
		putchar('\n');
	} while (t > 0);
	return 0;
}
