/*
 * utf8dump: the C oracle for TroffInput's decoding of a file's bytes
 * (test/TroffInputUtf8Test.Mod). It does what heirloom-doctools'
 * troff/n1.c, getch0, does with each byte it reads from a file, built
 * with EUC and in a UTF-8 locale, calling mbrtowc as getch0 does, and
 * prints what comes of each sequence of bytes, each followed by a
 * newline: the messages illseq gives and the characters getch0 keeps.
 *
 * The sequences are every one of one and two bytes from a set of 34
 * bytes, printed in full, then every one of three bytes from it and of
 * four and five from smaller sets, as checksums (FNV-1a over the lines
 * they would have printed), one for each first byte or first two.
 * TroffInputUtf8Test makes the same sequences and prints the same.
 * Built and run by tools/mkutf8dump, in C.UTF-8.
 *
 * What getch0 does is written out here, as it is in n1.c (2e9b0c6),
 * not taken from the file: it is a few lines in the middle of a
 * function.
 *
 * Part of poroff's tests: BSD 3-Clause (LICENSE).
 */

#include <limits.h>
#include <locale.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <wchar.h>

static const char	ifilt[32] = {
	0, 001, 002, 003, 0, 005, 006, 007, 010, 011, 012};

static char	mbbuf1[MB_LEN_MAX + 1];
static char	*mbbuf1p = mbbuf1;

static char	line[4096];
static size_t	len;

static void
put(const char *s)
{
	size_t	n = strlen(s);

	memcpy(line + len, s, n);
	len += n;
	line[len] = 0;
}

/* getch0's file branch for the byte b, from g2 to g4 */
static void
byte(int b)
{
	char	t[32];
	int	i;
	size_t	n;
	wchar_t	twc;
	mbstate_t	state;

	i = b & 0377;
	*mbbuf1p++ = i;
	*mbbuf1p = 0;
	if (*mbbuf1 & ~(wchar_t)0177) {
		memset(&state, 0, sizeof state);
		/* getch0 tests twc on -2 too, when mbrtowc has not set it:
		 * troff's twc is a global, and after a sequence above
		 * 1FFFFFH every sequence is bad at its first byte. That is
		 * fixed (decision 11), so the test is of a character. */
		twc = 0;
		if ((n = mbrtowc(&twc, mbbuf1, mbbuf1p - mbbuf1, &state))
				== (size_t)-1 || (n != (size_t)-2 &&
				twc & ~(wchar_t)0x1FFFFF)) {
			snprintf(t, sizeof t, " E%o", *mbbuf1 & 0377);
			put(t);
			mbbuf1p = mbbuf1;
			*mbbuf1p = 0;
			i &= 0177;
		} else if (n == (size_t)-2)
			return;
		else {
			mbbuf1p = mbbuf1;
			*mbbuf1p = 0;
			snprintf(t, sizeof t, " W%X", (unsigned)twc);
			put(t);
			return;
		}
	} else {
		mbbuf1p = mbbuf1;
		*mbbuf1p = 0;
		i &= 0177;
	}
	if (i >= 040 && i < 0177) {
		snprintf(t, sizeof t, " C%X", i);
		put(t);
		return;
	}
	if (i != 0177) {
		if (i != ifilt[i]) {
			snprintf(t, sizeof t, " I%o", i);
			put(t);
		}
		i = ifilt[i];
	} else {
		snprintf(t, sizeof t, " I%o", i);
		put(t);
	}
	/* IMP, 0 and 0177 are dropped, not being raw nor init */
	if (i == 0 || i == 0177 || i == 4)
		put(" D");
	else {
		snprintf(t, sizeof t, " C%X", i);
		put(t);
	}
}

static uint32_t	h;

static void
sum(void)
{
	size_t	k;

	for (k = 0; k < len; k++) {
		h ^= (unsigned char)line[k];
		h *= 16777619u;
	}
	h ^= '\n';
	h *= 16777619u;
}

/* the sequence s of n bytes, and a newline */
static void
seq(const unsigned char *s, int n, int print)
{
	char	t[8];
	int	k;

	len = 0;
	line[0] = 0;
	for (k = 0; k < n; k++) {
		snprintf(t, sizeof t, "%s%02X", k ? "." : "", s[k]);
		put(t);
	}
	put(":");
	for (k = 0; k < n; k++)
		byte(s[k]);
	byte('\n');
	if (print)
		printf("%s\n", line);
	else
		sum();
}

static const unsigned char	set[] = {
	0x00, 0x01, 0x04, 0x09, 0x0B, 0x1F, 0x20, 0x41, 0x7E, 0x7F,
	0x80, 0x8F, 0x90, 0x9F, 0xA0, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF,
	0xE0, 0xE1, 0xED, 0xEF, 0xF0, 0xF4, 0xF5, 0xF7, 0xF8, 0xFB,
	0xFC, 0xFD, 0xFE, 0xFF
};
#define NSET	(int)sizeof set

/* for four and five bytes: leads, and what may follow */
static const unsigned char	lead[] = {
	0xE0, 0xED, 0xF0, 0xF4, 0xF5, 0xF7, 0xF8, 0xFB, 0xFC, 0xFD
};
static const unsigned char	follow[] = {
	0x0A, 0x41, 0x80, 0x8F, 0x90, 0x9F, 0xA0, 0xBF, 0xC3
};
#define NLEAD	(int)sizeof lead
#define NFOLLOW	(int)sizeof follow

int
main(void)
{
	unsigned char	s[6];
	int	a, b, c, d, e;

	if (setlocale(LC_CTYPE, "C.UTF-8") == NULL) {
		fprintf(stderr, "utf8dump: no C.UTF-8 locale\n");
		return 1;
	}
	for (a = 0; a < NSET; a++) {
		s[0] = set[a];
		seq(s, 1, 1);
	}
	for (a = 0; a < NSET; a++)
		for (b = 0; b < NSET; b++) {
			s[0] = set[a];
			s[1] = set[b];
			seq(s, 2, 1);
		}
	for (a = 0; a < NSET; a++) {
		h = 2166136261u;
		for (b = 0; b < NSET; b++)
			for (c = 0; c < NSET; c++) {
				s[0] = set[a];
				s[1] = set[b];
				s[2] = set[c];
				seq(s, 3, 0);
			}
		printf("3 %02X %08X\n", set[a], (unsigned)h);
	}
	for (a = 0; a < NLEAD; a++)
		for (b = 0; b < NFOLLOW; b++) {
			h = 2166136261u;
			for (c = 0; c < NFOLLOW; c++)
				for (d = 0; d < NFOLLOW; d++) {
					s[0] = lead[a];
					s[1] = follow[b];
					s[2] = follow[c];
					s[3] = follow[d];
					seq(s, 4, 0);
					for (e = 0; e < NFOLLOW; e++) {
						s[4] = follow[e];
						seq(s, 5, 0);
					}
				}
			printf("45 %02X %02X %08X\n", lead[a], follow[b],
			    (unsigned)h);
		}
	return 0;
}
