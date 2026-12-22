MODULE RefFold;
(* RefFold: the keys of refer's -s and sortbib with their case folded,
   as sort -f folds them, for the two to sort in their own process
   (PLAN.md, Phase 13.1's #6b and Phase 13.2, chunk 2's #2b).

   GNU sort -f, as Fedora builds it (with its multibyte patch), in
   C.UTF-8, maps each character to its upper case (towupper, Unicode's
   simple mapping) and compares the results in UTF-8, so by code
   point: "élan" comes before "Émile", "ı" sorts with "I" and "ſ" with
   "S" (checked on Fedora, coreutils 9, 2026-12-14). A byte that is not
   part of a valid UTF-8 character is left as it is. With unicode
   FALSE only the ASCII letters are folded, as sort -f does under the
   C locale, and as upstream's sort does in any locale.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, Utf8, Unicode;

VAR
  unicode*: BOOLEAN;	(* fold every letter's case, or ASCII's only *)

(* s, to its first 0X, with its letters made capitals *)
PROCEDURE Fold*(s-: ARRAY OF CHAR): S.String;
  VAR d: S.String; i, j, k, n: LONGINT; r: Utf8.Rune; ch: CHAR;
BEGIN
  n := 0;
  WHILE (n < LEN(s)) & (s[n] # 0X) DO INC(n) END;
  (* an upper case takes at most 3 bytes where its letter took 2 *)
  NEW(d, 2 * n + 1);
  i := 0; j := 0;
  WHILE i < n DO
    ch := s[i];
    IF ch < 80X THEN
      IF (ch >= "a") & (ch <= "z") THEN ch := CAP(ch) END;
      d[j] := ch; INC(j); INC(i)
    ELSIF ~unicode THEN
      d[j] := ch; INC(j); INC(i)
    ELSE
      k := i;
      IF Utf8.Decode(s, k, r) & (k <= n) & Utf8.Encode(Unicode.ToUpper(r), d^, j) THEN
        i := k
      ELSE
        (* the invalid bytes as they are *)
        IF k > n THEN k := n END;
        WHILE i < k DO d[j] := s[i]; INC(j); INC(i) END
      END
    END
  END;
  d[j] := 0X;
  RETURN d
END Fold;

(* -1, 0 or 1 as a comes before b, is the same, or comes after, byte by
   byte to their first 0Xs *)
PROCEDURE Compare*(a-, b-: ARRAY OF CHAR): INTEGER;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (a[i] # 0X) & (a[i] = b[i]) DO INC(i) END;
  IF a[i] = b[i] THEN RETURN 0
  ELSIF a[i] < b[i] THEN RETURN -1
  ELSE RETURN 1
  END
END Compare;

BEGIN
  unicode := TRUE
END RefFold.
