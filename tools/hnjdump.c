/* LibHnj is dual licensed under LGPL and MPL; this file, which includes
 * upstream's troff/libhnj/hyphen.c, is under the GNU Library General
 * Public License, version 2 or later (LICENSE.d/COPYING.LGPL), as
 * TroffHnj is.
 */
/*
 * hnjdump: the oracle for TroffHnj (PLAN.md, Phase 8.1). It is built,
 * on Fedora only, by tools/mkhnjdump, with a copy of upstream's
 * troff/libhnj/hyphen.c patched with tools/hnjdump.patch (the
 * differences the user agreed to), and prints what it makes, in the
 * form test/TroffHnjDumpTest.Mod prints the module's, so the two can
 * be compared:
 *
 *	hnjdump NAME DICT WORDS	"dict NAME", then "can't load" if DICT
 *				can't be opened; or, for each line of
 *				WORDS (its newline left out), the word,
 *				a space and its hyphens, the levels
 *				hnj_hyphen_hyphenate gives
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>

#include "hyphen.c"

int
main(int argc, char **argv)
{
	HyphenDict	*hd;
	FILE	*f;
	char	*line = NULL, *hb;
	size_t	size = 0;
	ssize_t	len;

	if (argc != 4) {
		fprintf(stderr, "usage: hnjdump NAME DICT WORDS\n");
		return 2;
	}
	printf("dict %s\n", argv[1]);
	if ((hd = hnj_hyphen_load(argv[2])) == NULL) {
		printf("can't load\n");
		return 0;
	}
	if ((f = fopen(argv[3], "r")) == NULL) {
		perror(argv[3]);
		return 2;
	}
	while ((len = getline(&line, &size, f)) >= 0) {
		if (len > 0 && line[len - 1] == '\n')
			line[--len] = '\0';
		hb = malloc(len + 2);
		hnj_hyphen_hyphenate(hd, line, len, hb);
		fwrite(line, 1, len, stdout);
		printf(" %s\n", hb);
		free(hb);
	}
	fclose(f);
	free(line);
	hnj_hyphen_free(hd);
	return 0;
}
