/*
 * piclexdump: the C oracle for PicLex. It is upstream's pic with its
 * parser (picy.y's yyparse) replaced by the loop below, which reads
 * each picture's tokens through pic's own lexer (picl.l, made by flex)
 * and input (input.c, for.c, symtab.c), as yyparse would, and prints
 * one line for each: "tok N" and, for the tokens that carry one, the
 * value the lexer set (a number as %g and its 64 bits in hex). The
 * rest is main.c's: the lines outside the pictures copied, .lf lines,
 * the messages. getpid is fixed, so the "pid" definition is the same
 * on every run. tools/mkpiclexdump builds and runs it.
 *
 * Part of poroff's tests: BSD 3-Clause (LICENSE). It is linked with
 * upstream's pic, Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE).
 */

#include <stdio.h>
#include <string.h>
#include "pic.h"
#include "y.tab.h"

YYSTYPE yylval;
YYSTYPE y;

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
		case TROFF: case TEXT: case VARNAME: case PLACENAME:
		case DOSTR: case THENSTR: case ELSESTR:
			putchar(' ');
			pstring(yylval.p);
			break;
		case NUMBER:
			memcpy(&bits, &yylval.f, sizeof bits);
			printf(" %g %016llx", yylval.f, bits);
			break;
		case DEFNAME:
			putchar(' ');
			pstring(yylval.st->s_name);
			break;
		case CORNER: case ATTR: case DIR: case TEXTATTR: case HEAD:
		case NTH:
			printf(" %d", yylval.i);
			break;
		default:
			/* a byte above 127 is a negative token too, maybe
			   before any .PE was read */
			if (t < 0 && PEstring != NULL) {
				putchar(' ');
				pstring(PEstring);
			}
		}
		putchar('\n');
	} while (t > 0);
	return 0;
}
