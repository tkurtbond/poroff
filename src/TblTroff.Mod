MODULE TblTroff;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblTroff: the troff tbl writes around a table and for its text
   blocks: saving and restoring fill mode, the line numbers troff is
   told, warnings turned off and on, the registers named, and a text
   block (T{ ... T}) read and written as a diversion.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: tf.c (savefill,
   rstofill, endoff, ifdivert, saveline, restline, cleanfc, warnoff,
   warnon, svgraph), tg.c (get_text, untext, nreg), t0.c (texstr),
   under its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "tf.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - A table's text blocks are named, in turn, by the 62 letters and
     digits of texstr (in which Y comes before X), then by the numbers
     from 300.

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - At name 4096 a block is "Too many text block diversions", and the
     table is given up: the C keeps a block's name number in place of
     its entry's string pointer, and point() takes 4096 and up for a
     pointer, so a table had at most 3858 blocks. An Entry here says
     which it is, so the numbers go on, and troff takes them, written
     with .do (decision of 2026-11-23).
   - A size troff's \sN can't read (two digits from 40, two after a
     sign, as +12, or more than two) was written so, and troff read its
     first digit only. Here it is written \s[N] (decision of 2026-11-23).
   - A text block not ended by T} before the end of the input: the C
     takes the rest of the line after it from what its line buffer
     held. Here there is none.
   - endoff cleared the registers of the vertical lines of the first
     MAXHEAD lines only (MAXHEAD the format lines tbl has room for),
     each named "#" and 'a' plus the line's number, which is not the
     register's name. Here each line's own register is cleared, and #a
     too when the C cleared it, as mm tests #a for a table under way. *)

IMPORT RoffOut, S := RoffStrings, In := TblInput, T := TblTable;

CONST
  NLetters = 62;  (* the names in texstr *)
  FirstNumber = 300;  (* the first text block named by a number *)

VAR
  texstr: ARRAY NLetters + 1 OF CHAR;

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Line(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s); RoffOut.Char(0AX)
END Line;

PROCEDURE Int(n: INTEGER);
BEGIN RoffOut.Int(n)
END Int;

PROCEDURE Ln;
BEGIN RoffOut.Char(0AX)
END Ln;

(* Name: a text block's register name, a byte or a number *)
PROCEDURE Name*(n: INTEGER);
BEGIN
  IF n < 128 THEN RoffOut.Char(CHR(n)) ELSE Int(n) END
END Name;

(* nreg: troff's reference to register n with c after it *)
PROCEDURE Nreg*(n: INTEGER; c: CHAR);
BEGIN
  IF n < 128 THEN Str("\n("); RoffOut.Char(CHR(n)); RoffOut.Char(c)
  ELSE Str("\n["); Int(n); RoffOut.Char(c); RoffOut.Char("]")
  END
END Nreg;

(* NewTable: text block names start again for each table (getcomm) *)
PROCEDURE NewTable*;
BEGIN
  T.texct := 0; T.texname := ORD(texstr[0]); T.texct2 := -1
END NewTable;

PROCEDURE WarnOff*;
BEGIN Line(".if \n(.X>0 .do warn -mac -reg")
END WarnOff;

PROCEDURE WarnOn*;
BEGIN Line(".if \n(.X>0 .do warn \n(w.")
END WarnOn;

(* savefill: fill mode, vertical spacing, size and indent, in macro SF *)
PROCEDURE SaveFill*;
BEGIN
  Str(".de "); Int(T.SF); Line(" 00");
  Line(".ps \n(.s");
  Line(".vs \n(.vu");
  Line(".in \n(.iu");
  Line(".if \n(.u .fi");
  Line(".if \n(.j .ad");
  Line(".if \n(.j=0 .na");
  Line(".00");
  Line(".nf");
  (* the box's offset, on terminals *)
  Line(".nr #~ 0");
  Line(".if n .nr #~ 0.6n")
END SaveFill;

PROCEDURE RstoFill*;
BEGIN RoffOut.Char("."); Int(T.SF); Ln
END RstoFill;

PROCEDURE EndOff*;
  VAR i: INTEGER;
BEGIN
  WarnOff;
  IF (T.Linestop(0) # 0) & (T.Linestop(0) # 1) THEN Line(".nr #a 0") END;
  FOR i := 0 TO T.nlin - 1 DO
    IF T.Linestop(i) # 0 THEN
      Str(".nr #");
      RoffOut.Char(CHR((T.Linestop(i) + ORD("a") - 1) MOD 100H)); Line(" 0")
    END
  END;
  FOR i := 0 TO T.texct - 1 DO
    Str(".rm "); RoffOut.Char(texstr[i]); Line("+")
  END;
  FOR i := FirstNumber TO T.texct2 DO
    Str(".do rm "); Int(i); Line("+")
  END;
  WarnOn;
  Str(".lf "); Int(In.iline - 1); RoffOut.Char(" "); Line(In.ifile^);
  Line(T.last^)
END EndOff;

PROCEDURE IfDivert*;
BEGIN
  Line(".ds #d .d");
  Line(".if \(ts\n(.z\(ts\(ts .ds #d nl")
END IfDivert;

PROCEDURE SaveLine*;
BEGIN
  Str(".lf 2 table-at-line-"); Int(In.iline - 1); Str("-of-");
  Line(In.ifile^);
  Line(".de 00"); Line("..");
  Line(".do nr w. \n[.warn]");
  WarnOff;
  Line(".if \n+(b.=1 .nr d. \n(.c-\n(c.-1");
  WarnOn;
  In.linstart := In.iline
END SaveLine;

PROCEDURE RestLine*;
BEGIN
  WarnOff;
  Str(".if \n-(b.=0 .nr c. \n(.c-\n(d.-"); Int(In.iline - In.linstart); Ln;
  WarnOn;
  Str(".lf "); Int(In.iline); RoffOut.Char(" "); Line(In.ifile^);
  In.linstart := 0
END RestLine;

(* putfont: troff's change to font fn, of which it reads two bytes at
   most; nothing for "" *)
PROCEDURE Putfont*(fn-: ARRAY OF CHAR);
BEGIN
  IF fn[0] # 0X THEN
    IF fn[1] # 0X THEN Str("\f("); RoffOut.Char(fn[0]); RoffOut.Char(fn[1])
    ELSE Str("\f"); RoffOut.Char(fn[0])
    END
  END
END Putfont;

(* putsize: troff's change to size s; nothing for "". troff's \sN reads
   two digits only if the first is 1, 2 or 3, so \s40 is size 4 and a
   0 in the text, and \s+N or \s-N one digit only, so \s+12 is +1 and
   a 2. The C quit at sizes over 36, but wrote the others so. A size
   the short form can't carry is written \s[N], which troff reads whole
   (decision of 2026-11-23). *)
PROCEDURE Putsize*(s-: ARRAY OF CHAR);
  VAR i, n: LONGINT;
BEGIN
  IF s[0] # 0X THEN
    i := 0;
    IF (s[0] = "+") OR (s[0] = "-") THEN i := 1 END;
    n := S.Length(s) - i;
    IF (n > 2) OR (n = 2) & ((i = 1) OR (s[i] < "1") OR (s[i] > "3")) THEN
      Str("\s["); Str(s); RoffOut.Char("]")
    ELSE
      Str("\s"); Str(s)
    END
  END
END Putsize;

PROCEDURE CleanFc*;
BEGIN Line(".fc")
END CleanFc;

PROCEDURE SvGraph*;
BEGIN Line(".nr #D .2m")
END SvGraph;

PROCEDURE UnText*;
BEGIN
  RstoFill;
  Line(".nf");
  Str(".ll \n("); Int(T.SL); Line("u")
END UnText;

(* get_text: the text block of entry (ilin, icol), from the lines up to
   T}, as a diversion; rest is what follows T} and the tab on its line.
   There is no limit to a table's blocks (see above). *)
PROCEDURE GetText*(ilin, icol: INTEGER; fn, sz: S.String;
    VAR rest: S.String): T.Entry;
  VAR line: In.Buffer; n: LONGINT; vs: S.String; name: INTEGER;
    tab: CHAR; more: BOOLEAN;
BEGIN
  IF T.texname = 0 THEN T.texct2 := FirstNumber; T.texname := FirstNumber END;
  IF ~T.textflg THEN
    (* the line length before the table *)
    Str(".nr "); Int(T.SL); Line(" \n(.lu");
    T.textflg := TRUE
  END;
  Line(".eo");
  Str(".am "); Int(icol + 80); Line(" 00");
  Line(".br");
  IF T.texct2 < 0 THEN Str(".di "); Name(T.texname); Line("+")
  ELSE Str(".do di "); Int(T.texct2); Line("+")
  END;
  RstoFill;
  IF fn[0] # 0X THEN
    Str(".nr "); Int(T.S1); Line(" \n(.f"); Str(".ft "); Line(fn^)
  END;
  Line(".ft \n(.f");  (* protects the font *)
  vs := T.Vsize(T.Stynum(ilin), icol);
  IF (sz[0] # 0X) OR (vs[0] # 0X) THEN
    Str(".nr "); Int(T.S2); Line(" \n(.v");
    IF vs[0] = 0X THEN vs := S.New("\n(.s+2") END;
    IF sz[0] # 0X THEN Str(".ps "); Line(sz^) END;
    Str(".vs "); Line(vs^);
    Str(".if \n("); Int(T.S2); Str("u>\n(.vu .sp \n("); Int(T.S2);
    Line("u-\n(.vu")
  END;
  IF T.cll[icol][0] # 0X THEN
    Str(".ll "); Str(T.cll[icol]^); Line("n")
  ELSE
    Str(".ll \n("); Int(T.SL); Str("u*"); Int(T.Ctspan(ilin, icol));
    Str("u/"); Int(T.ncol + 1); Line("u")
  END;
  Str(".if \n(.l<\n("); Int(icol + T.CRight); Str(" .ll \n(");
  Int(icol + T.CRight); Line("u");
  IF T.Ctype(ilin, icol) = ORD("a") THEN Line(".ll -2n") END;
  Line(".in 0");
  tab := CHR(T.tab);
  line := NIL;
  LOOP
    more := In.Gets1(line, n);
    IF ~more THEN EXIT END;
    IF (line[0] = "T") & (line[1] = "}") & (line[2] = tab) & (tab # 0X) THEN
      EXIT
    END;
    IF S.Equal(line^, "T}") THEN EXIT END;
    (* as the C, which writes up to a NUL *)
    Line(line^)
  END;
  IF fn[0] # 0X THEN Str(".ft \n("); Int(T.S1); Ln END;
  IF sz[0] # 0X THEN Line(".br"); Line(".ps"); Line(".vs") END;
  Line(".br");
  Line(".di");
  IF T.texct2 < 0 THEN
    Str(".nr "); Name(T.texname); Line("| \n(dn");
    Str(".nr "); Name(T.texname); Line("- \n(dl")
  ELSE
    Str(".do nr "); Int(T.texct2); Line("| \n(dn");
    Str(".do nr "); Int(T.texct2); Line("- \n(dl")
  END;
  Line(".00");
  Line(".ec \");
  IF more & (line[2] # 0X) THEN rest := S.Sub(line^, 3, n - 3)
  ELSE rest := S.New("")
  END;
  name := T.texname;
  IF T.texct2 < 0 THEN
    INC(T.texct);
    IF T.texct < NLetters THEN T.texname := ORD(texstr[T.texct])
    ELSE T.texname := 0
    END
  ELSE
    INC(T.texct2); T.texname := T.texct2
  END;
  RETURN T.Text(name)
END GetText;

BEGIN
  texstr := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWYXZ0123456789"
END TblTroff.
