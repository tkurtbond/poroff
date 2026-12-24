MODULE GrapOut;
(*
 * Written in Oberon-2 for poroff, in place of C from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapOut: where grap writes a graph's pic as it parses the graph,
   the C's tfd, kept in memory until the graph's ".G2", when print
   writes it after the coordinate systems' definitions.

   Written for poroff, in place of heirloom-doctools' grap/main.c's
   temporary file (tfd, tempfile), at 2e9b0c6; the code that writes
   to it is grap's, under the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE).

   What the C does, which this keeps: what grap writes to tfd waits
   until the graph's end, so it comes after anything written straight
   to the output in the meantime (the ".lf" lines of copy's files).

   What it fixes and changes:
   - The C made a temporary file (/var/tmp/grapXXXXXX) at its start,
     even with no graph, and left it behind on a fatal error; here the
     graph is kept in memory, and no file is made.
   - -d: the C wrote the graph to standard output as it was made, and
     then copied "grap.temp" (which it had removed) and closed
     standard output (decision 11); here, by the user's #5a of
     2026-12-14, the graph is written to standard output as it is
     made, and nothing is copied after. *)

IMPORT RoffOut, RoffReals;

TYPE
  Text = POINTER TO ARRAY OF CHAR;

VAR
  direct*: BOOLEAN;  (* -d: written straight to standard output *)
  buf: Text;
  len: LONGINT;

PROCEDURE Char*(c: CHAR);
VAR t: Text; i: LONGINT;
BEGIN
  IF direct THEN RoffOut.Char(c)
  ELSE
    IF len >= LEN(buf^) THEN
      NEW(t, 2 * LEN(buf^));
      FOR i := 0 TO len - 1 DO t[i] := buf[i] END;
      buf := t
    END;
    buf[len] := c; INC(len)
  END
END Char;

(* s, to its first NUL *)
PROCEDURE String*(s-: ARRAY OF CHAR);
VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Char(s[i]); INC(i) END
END String;

PROCEDURE Ln*;
BEGIN
  Char(0AX)
END Ln;

(* n as "%d" (no n here is near HUGEINT's least) *)
PROCEDURE Int*(n: HUGEINT);
VAR d: ARRAY 24 OF CHAR; i: INTEGER;
BEGIN
  IF n < 0 THEN Char("-"); n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + SHORT(SHORT(n MOD 10))); n := n DIV 10; INC(i)
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); Char(d[i]) END
END Int;

(* x as "%g" *)
PROCEDURE G*(x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); String(s)
END G;

(* The graph so far, written to standard output, and forgotten *)
PROCEDURE Copy*;
BEGIN
  RoffOut.Bytes(buf^, len); len := 0
END Copy;

(* The graph so far forgotten: a new graph begun *)
PROCEDURE Clear*;
BEGIN
  len := 0
END Clear;

BEGIN
  direct := FALSE; NEW(buf, 4096); len := 0
END GrapOut.
