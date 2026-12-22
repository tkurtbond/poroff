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
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 */

/*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*/
/*	  All Rights Reserved  	*/

/*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Portions Copyright (c) 2014 Carsten Kunze <carsten.kunze@arcor.de>
 */

/*
 * termdump: the oracle for TroffTerm (PLAN.md, Phase 9.1, chunk 2). It
 * is built, on Fedora only, by tools/mktermdump, with upstream's
 * stuff/bst/bst.c. n10.c can't be linked alone (ptinit sets half of
 * nroff), so ptinit's reading of the table, skipstr, getstr, getint,
 * findch and addch are copied here from troff/nroff.d/n10.c at
 * 2e9b0c6 as they are, only the formatter's settings after the read
 * left out. It prints the table in the form
 * test/TroffTermDumpTest.Mod prints TroffTerm's, so the two can be
 * compared:
 *
 *	termdump PREFIX NAME [utf8]	the table for -T NAME, read from
 *					PREFIX NAME ("locale" as "utf8"
 *					with utf8, else as "lp")
 *
 * Its messages begin "termdump: ", as the tests' do, and it exits as
 * ptinit does. mktermdump builds it with -fsanitize=address, so a
 * test table that makes the C read past its buffer (where TroffTerm
 * differs, decision 11) fails here instead of giving what it found.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <ctype.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include "bst.h"

#define	NROFFCHARS	1024	/* NCHARS when ptinit runs: morechars(1) */
#define	_SPECCHAR_ST	256

#define hex2nibble(x) ((x)>='0' && (x)<='9' ? (x)-'0'    : \
                       (x)>='A' && (x)<='F' ? (x)-'A'+10 : \
                                              (x)-'a'+10 )

static struct {		/* tw.h's struct t */
	int	bset;
	int	breset;
	int	Hor;
	int	Vert;
	int	Newline;
	int	Char;
	int	Em;
	int	Halfline;
	int	Adj;
	char	*twinit;
	char	*twrest;
	char	*twnl;
	char	*hlr;
	char	*hlf;
	char	*flr;
	char	*bdon;
	char	*bdoff;
	char	*iton;
	char	*itoff;
	char	*ploton;
	char	*plotoff;
	char	*up;
	char	*down;
	char	*right;
	char	*left;
	char	**codetab;
	char	*width;
} t;

static char *termtab, *devname;
static int nchtab, utf8, tlp, nch;
static char *names[NROFFCHARS];	/* each entry's name, for the dump */

static int bst_strcmp(union bst_val, union bst_val);
static struct bst chnames = { NULL, bst_strcmp };

static char *skipstr(char *);
static char *getstr(char *, char *);
static char *getint(char *, int *);
static int findch(const char *);
static int addch(char *);

static void
errprint(const char *s, ...)
{
	va_list ap;

	va_start(ap, s);
	fprintf(stderr, "termdump: ");
	vfprintf(stderr, s, ap);
	fprintf(stderr, "\n");
	va_end(ap);
}

static void
ptinit(int utf8locale)
{
	int i, j;
	char *p, c, *p2;
	char *tt;
	size_t ttl;
	int nread, fd;
	struct stat stbuf;
	char *check;
	int nl;
	size_t codsiz;
	char *codestr;
	char *code;

	check = malloc(1024);
	ttl = strlen(termtab) + strlen(devname) + 1 + 4;
	tt = malloc(ttl);
	strcpy(tt, termtab);
	if (strcmp(devname, "locale")) {
		strcat(tt, devname);
		if (!strcmp(devname, "lp"))
			tlp = 1;
	}
	else {
		if (utf8locale) {
			utf8 = 1;
			strcat(tt, "utf8");
		} else
		{
			tlp = 1;
			strcat(tt, "lp");
		}
	}
	if ((fd = open(tt, O_RDONLY)) < 0) {
		errprint("cannot open %s", tt);
		exit(-1);
	}
	fstat(fd, &stbuf);
	codestr = malloc(stbuf.st_size + 1);
	nread = read(fd, codestr, stbuf.st_size);
	close(fd);
	codestr[stbuf.st_size] = 0;

	p = codestr;
	codsiz = 0;
	while (1) {
		i = 0;
		while ((c = *p) && c != '\n') {
			check[i++] = c;
			p++;
		}
		check[i] = 0;
		if (!c) {
			errprint("Unexpected end of %s", tt);
			exit(1);
		}
		while (*p == '\n') p++;
		if (!strcmp(check, "charset")) break;
		j = 0;
		while (j < i &&  check[j] != ' ' && check[j] != '\t' ) j++;
		while (j < i && (check[j] == ' ' || check[j] == '\t')) j++;
		codsiz += i-j;
	}
	while (1) {
		char c0;
		int cmt;
		i = 0;
		while ((c = *p) && c != ' ' && c != '\t' && c != '\n') {
			p++;
			if (!i++) c0 = c;
		}
		if (i == 1 && c0 == '#' && c == ' ') {
			cmt = 1;
		} else {
			cmt = 0;
		}
		if (!cmt) {
			while ((c = *p) && (c == ' ' || c == '\t')) p++;
			while ((c = *p) && c >= '0' && c <= '9') p++;
			while ((c = *p) && (c == ' ' || c == '\t')) p++;
			while ((c = *p) && c != ' ' && c != '\t' && c != '\n') {
				p++;
				codsiz++;
			}
			codsiz++;
		}
		while ((c = *p) && c != '\n') p++;
		if (!c) break;
		while (*p == '\n') p++;
	}

	t.codetab = calloc(NROFFCHARS-_SPECCHAR_ST, sizeof *t.codetab);
	t.width = calloc(NROFFCHARS, sizeof *t.width);
	code = malloc(codsiz);

	p = codestr;
	p2 = code;
	p = skipstr(p);		/* skip over type, could check */
	p = skipstr(p); p = getint(p, &t.bset);
	p = skipstr(p); p = getint(p, &t.breset);
	p = skipstr(p); p = getint(p, &t.Hor);
	p = skipstr(p); p = getint(p, &t.Vert);
	p = skipstr(p); p = getint(p, &t.Newline);
	p = skipstr(p); p = getint(p, &t.Char);
	p = skipstr(p); p = getint(p, &t.Em);
	p = skipstr(p); p = getint(p, &t.Halfline);
	p = skipstr(p); p = getint(p, &t.Adj);
	p = skipstr(p); p = getstr(p, t.twinit  = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.twrest  = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.twnl    = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.hlr     = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.hlf     = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.flr     = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.bdon    = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.bdoff   = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.iton    = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.itoff   = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.ploton  = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.plotoff = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.up      = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.down    = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.right   = p2); p2 += strlen(p2)+1;
	p = skipstr(p); p = getstr(p, t.left    = p2); p2 += strlen(p2)+1;

	p = getstr(p, check);
	if (strcmp(check, "charset") != 0) {
		errprint("device table apparently curdled");
		exit(1);
	}

	for (i = 0; i < _SPECCHAR_ST; i++)
		t.width[i] = 1;	/* default widths */

	i = 0;
	nl = 1;
next_line:
	while (p < codestr + nread) {
		char *s;
		while ((c = *p) == ' ' || c == '\t' || c == '\n') {
			if (c == '\n') nl = 1;
			p++;
		}
		if (c == '#' && !nl) {
			while (*p && *p != '\n') p++;
			while (*p == '\n') p++;
		}
		if (!*p) break; /* last line ends with comment */
		nl = 0;
		if (i + _SPECCHAR_ST >= NROFFCHARS) {
			errprint("too many names in charset for %s", tt);
			exit(1);
		}
		s = p;
		j = 0;
		while ((c = *p) != ' ' && c != '\t') {
			p++;
			j++;
		}
		if (j == 1 && p[-1] == '#' && c == ' ') {
			while (*p && *p != '\n') p++;
			goto next_line;
		}
		*p++ = '\0';
		while (*p == ' ' || *p == '\t')
			p++;
		t.width[i+_SPECCHAR_ST] = *p++ - '0';
		while (*p == ' ' || *p == '\t')
			p++;
		t.codetab[i] = p2;
		p = getstr(p, p2);	/* compress string */
		p2 += strlen(p2) + 1;
		p++;
		names[i] = strdup(s);	/* termdump's: for the dump */
		i++;
		addch(s);
	}
	nchtab = nch;
	free(codestr);
	free(tt);
	free(check);
}

static char *
skipstr (	/* skip over leading space plus string */
    char *s
)
{
	while (*s == ' ' || *s == '\t' || *s == '\n')
		s++;
	while (*s != ' ' && *s != '\t' && *s != '\n')
		if (*s++ == '\\')
			s++;
	return s;
}

static char *
getstr (	/* find next string in s, copy to t */
    char *s,
    char *_t
)
{
	int quote = 0;

	while (*s == ' ' || *s == '\t' || *s == '\n')
		s++;
	if (*s == '"') {
		s++;
		quote = 1;
	}
	for (;;) {
		if (quote && *s == '"') {
			s++;
			break;
		}
		if (!quote && (*s == ' ' || *s == '\t' || *s == '\n'))
			break;
		if (*s != '\\')
			*_t++ = *s++;
		else {
			s++;	/* skip \\ */
			if (isdigit((unsigned char)s[0]) &&
			    isdigit((unsigned char)s[1]) &&
			    isdigit((unsigned char)s[2])) {
				*_t++ = (s[0]-'0')<<6 | (s[1]-'0')<<3 | (s[2]-'0');
				s += 2;
			} else if (s[0] == 'x' &&
			           isxdigit((unsigned char)s[1]) &&
			           isxdigit((unsigned char)s[2])) {
				*_t++ = hex2nibble(s[1]) << 4 |
				       hex2nibble(s[2])      ;
				s += 2;
			} else if (isdigit((unsigned char)s[0])) {
				*_t++ = *s - '0';
			} else if (*s == 'b') {
				*_t++ = '\b';
			} else if (*s == 'n') {
				*_t++ = '\n';
			} else if (*s == 'r') {
				*_t++ = '\r';
			} else if (*s == 't') {
				*_t++ = '\t';
			} else {
				*_t++ = *s;
			}
			s++;
		}
	}
	*_t = '\0';
	return s;
}

static char *
getint (	/* find integer at s */
    char *s,
    int *pn
)
{
	int base;

	while (*s == ' ' || *s == '\t' || *s == '\n')
		s++;
	base = (*s == '0') ? 8 : 10;
	*pn = 0;
	while (isdigit((unsigned char)*s))
		*pn = base * *pn + *s++ - '0';
	return s;
}

static int
findch(const char *s) {
	struct bst_node *n;
	if (bst_srch(&chnames, (union bst_val)(void *)s, &n))
		return 0;
	return n->data.i + _SPECCHAR_ST;
}

static int
addch(char *s) {
	avl_add(&chnames, (union bst_val)(void *)strdup(s),
	    (union bst_val)(int)nch);
	return nch++ + _SPECCHAR_ST;
}

static int
bst_strcmp(union bst_val a, union bst_val b) {
	return strcmp(a.p, b.p);
}

/* s quoted, its bytes outside printable ASCII, " and \ as \ooo */
static void
str(const char *what, const char *s)
{
	printf("%s \"", what);
	for (; *s; s++) {
		unsigned char c = *s;
		if (c < 040 || c > 0176 || c == '"' || c == '\\')
			printf("\\%03o", c);
		else
			putchar(c);
	}
	printf("\"\n");
}

/* The specnames' names, and some that aren't in any table */
static const char *const probes[] = {
	"hy", "em", "ru", "\\-", "fi", "fl", "ff", "Fi", "Fl", "aa", "ga",
	"ul", "rn", "br", "lh", "__", "nosuch", "", NULL
};

int
main(int argc, char **argv)
{
	int i;

	if (argc < 3 || argc > 4) {
		fprintf(stderr, "usage: termdump PREFIX NAME [utf8]\n");
		return 2;
	}
	termtab = argv[1];
	devname = argv[2];
	ptinit(argc == 4);
	printf("table %s%s\n", termtab, devname);
	printf("utf8 %d lp %d\n", utf8, tlp);
	printf("bset %d\nbreset %d\nHor %d\nVert %d\nNewline %d\nChar %d\n"
	    "Em %d\nHalfline %d\nAdj %d\n", t.bset, t.breset, t.Hor, t.Vert,
	    t.Newline, t.Char, t.Em, t.Halfline, t.Adj);
	str("twinit", t.twinit); str("twrest", t.twrest);
	str("twnl", t.twnl); str("hlr", t.hlr); str("hlf", t.hlf);
	str("flr", t.flr); str("bdon", t.bdon); str("bdoff", t.bdoff);
	str("iton", t.iton); str("itoff", t.itoff);
	str("ploton", t.ploton); str("plotoff", t.plotoff);
	str("up", t.up); str("down", t.down); str("right", t.right);
	str("left", t.left);
	printf("count %d\n", nchtab);
	for (i = 0; i < nchtab; i++) {
		printf("%d width %d find %d ", i + _SPECCHAR_ST,
		    t.width[i + _SPECCHAR_ST], findch(names[i]));
		str("name", names[i]);
		str("  code", t.codetab[i]);
	}
	for (i = 0; probes[i]; i++) {
		printf("find %d ", findch(probes[i]));
		str("probe", probes[i]);
	}
	return 0;
}
