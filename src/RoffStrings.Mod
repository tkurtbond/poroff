MODULE RoffStrings;
(* RoffStrings: strings of any length, for the C tools' char *: file
   names, arguments, environment values. A String holds its characters
   and a 0X after them, in an array exactly that long, so s^ can be
   passed wherever an ARRAY OF CHAR is wanted (UnixFiles.OpenRead, Err).

   Also two C library functions the tools lean on, with the C's results
   exactly: atoi, which reads every number given glued to an option, and
   POSIX basename (libgen.h), which tbl and eqn take their names from.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

TYPE
  String* = POINTER TO ARRAY OF CHAR;

(* The length of s: up to its first 0X, or all of it *)
PROCEDURE Length*(s-: ARRAY OF CHAR): LONGINT;
  VAR n: LONGINT;
BEGIN
  n := 0; WHILE (n < LEN(s)) & (s[n] # 0X) DO INC(n) END;
  RETURN n
END Length;

(* s[start .. start+len-1] as a String, cut at s's end *)
PROCEDURE Sub*(s-: ARRAY OF CHAR; start, len: LONGINT): String;
  VAR r: String; n, i: LONGINT;
BEGIN
  (* s's length, but measured no further than the part wanted: dpost
     takes words from buffers far longer (PLAN.md, Phase 14.2), and the
     part is the same whether s ends there or after *)
  n := 0;
  WHILE (n < start + len) & (n < LEN(s)) & (s[n] # 0X) DO INC(n) END;
  IF start > n THEN start := n END;
  IF len > n - start THEN len := n - start END;
  IF len < 0 THEN len := 0 END;
  NEW(r, len + 1);
  FOR i := 0 TO len - 1 DO r[i] := s[start + i] END;
  r[len] := 0X;
  RETURN r
END Sub;

(* A copy of s as a String *)
PROCEDURE New*(s-: ARRAY OF CHAR): String;
BEGIN
  RETURN Sub(s, 0, Length(s))
END New;

(* a followed by b *)
PROCEDURE Concat*(a-, b-: ARRAY OF CHAR): String;
  VAR r: String; na, nb, i: LONGINT;
BEGIN
  na := Length(a); nb := Length(b);
  NEW(r, na + nb + 1);
  FOR i := 0 TO na - 1 DO r[i] := a[i] END;
  FOR i := 0 TO nb - 1 DO r[na + i] := b[i] END;
  r[na + nb] := 0X;
  RETURN r
END Concat;

(* a, b and c, one after the other: a directory, "/" and a name *)
PROCEDURE Concat3*(a-, b-, c-: ARRAY OF CHAR): String;
  VAR ab: String;
BEGIN
  ab := Concat(a, b);
  RETURN Concat(ab^, c)
END Concat3;

(* Whether s and t hold the same characters, up to their 0Xs *)
PROCEDURE Equal*(s-, t-: ARRAY OF CHAR): BOOLEAN;
  VAR i, n: LONGINT;
BEGIN
  (* one pass that stops at the first difference, as strcmp does: the
     linear searches of the fonts' names call this most (Phase 14.2) *)
  n := LEN(s); IF LEN(t) < n THEN n := LEN(t) END;
  i := 0;
  WHILE (i < n) & (s[i] = t[i]) & (s[i] # 0X) DO INC(i) END;
  IF i < n THEN RETURN (s[i] = t[i]) END;
  (* one ran out: the same if the other ends there too *)
  RETURN ((i = LEN(s)) OR (s[i] = 0X)) & ((i = LEN(t)) OR (t[i] = 0X))
END Equal;

(* Whether ch is white space in the C locale, as isspace says *)
PROCEDURE IsSpace*(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch >= 09X) & (ch <= 0DX)
END IsSpace;

(* The int that strtol(&s[i], &end, 10) gives, as Atoi says below,
   with i then made end: it is left after the number, or unchanged if
   there are no digits. Unlike Atoi it looks no further than the
   number, so it can read through a long buffer. *)
PROCEDURE Strtol*(s-: ARRAY OF CHAR; VAR i: LONGINT): INTEGER;
  CONST
    Limit = -922337203685477580; (* MIN(HUGEINT) DIV 10, rounded up *)
  VAR v: HUGEINT; d, last: INTEGER; neg, over: BOOLEAN; j, start: LONGINT;
BEGIN
  j := i;
  WHILE (j < LEN(s)) & IsSpace(s[j]) DO INC(j) END;
  neg := FALSE;
  IF (j < LEN(s)) & ((s[j] = "-") OR (s[j] = "+")) THEN
    neg := s[j] = "-"; INC(j)
  END;
  (* v is minus the magnitude, so MIN(HUGEINT) fits; its last digit may
     be 8 below Limit * 10 for a negative number, 7 for a positive one *)
  IF neg THEN last := 8 ELSE last := 7 END;
  v := 0; over := FALSE; start := j;
  WHILE (j < LEN(s)) & (s[j] >= "0") & (s[j] <= "9") DO
    d := ORD(s[j]) - ORD("0");
    IF ~over THEN
      IF (v < Limit) OR (v = Limit) & (d > last) THEN over := TRUE
      ELSE v := v * 10 - d
      END
    END;
    INC(j)
  END;
  IF j > start THEN i := j END;
  IF over THEN
    IF neg THEN v := MIN(HUGEINT) ELSE v := MAX(HUGEINT) END
  ELSIF ~neg THEN v := -v
  END;
  v := v MOD 100000000H;
  IF v >= 80000000H THEN v := v - 100000000H END;
  RETURN SHORT(v)
END Strtol;

(* The int that C's atoi gives for the string at s[i]: (int)strtol(s,
   NULL, 10), as glibc and the BSDs on a 64-bit system do it. White
   space is skipped, then an optional sign and decimal digits are read;
   anything else ends the number, and no digits give 0. A number beyond
   a 64-bit long is held at LONG_MAX or LONG_MIN, and the long is then
   cut to its low 32 bits, so atoi("4294967297") is 1 and
   atoi("99999999999999999999") is -1. On a 32-bit system strtol holds
   at the 32-bit limits instead; poroff does as the 64-bit reference
   does everywhere. *)
PROCEDURE Atoi*(s-: ARRAY OF CHAR; i: LONGINT): INTEGER;
BEGIN
  RETURN Strtol(s, i)
END Atoi;

(* The last part of path, as POSIX basename (libgen.h) gives it:
   slashes at the end are dropped first; "" gives ".", and a path of
   slashes only gives "/". *)
PROCEDURE Basename*(path-: ARRAY OF CHAR): String;
  VAR e, b: LONGINT;
BEGIN
  e := Length(path);
  IF e = 0 THEN RETURN New(".") END;
  WHILE (e > 0) & (path[e - 1] = "/") DO DEC(e) END;
  IF e = 0 THEN RETURN New("/") END;
  b := e;
  WHILE (b > 0) & (path[b - 1] # "/") DO DEC(b) END;
  RETURN Sub(path, b, e - b)
END Basename;

END RoffStrings.
