MODULE EqnIo;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* EqnIo: eqn's state, its input and its messages.

   Ported from heirloom-doctools' eqn/glob.c (the globals), eqn/lex.c
   (gtc, openinfile, pbstr and putbak), eqn/io.c (error, oalloc, ofree,
   setps, nrwid, init) and eqn/size.c (tsize), and e.h's macros (EM,
   EFFPS), at 2e9b0c6, with their NEQN parts for neqn (one program for
   both, the choice made at run time by SetNeqn), under their licence,
   the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Their headers:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983-1988, 2001 by Sun Microsystems, Inc.
	All rights reserved.

	from OpenSolaris "io.c	1.10	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)io.c	1.13 (gritter) 1/13/08

	Changes Copyright (c) 2014 Carsten Kunze (carsten.kunze at arcor.de)

   What the C does, which this keeps:
   - gtc gives a byte of the file as 0 .. 255, but a byte pushed back
     as the signed char it is in the pushback buffer: -128 .. -1 for
     80H .. FFH, so that FFH pushed back is EOF. With no in-line
     delimiters (0) a NUL byte is one.
   - linect counts the newlines read from the file, from 1, again for
     each file; eqline is the line an equation began on.
   - Sizes and heights are C floats, each operation rounded to a float
     (Single, so the x87 on i386 agrees).

   What it changes, as GNU eqn does (the user's #1b, 2026-12-13): an
   in-line delimiter ("delim", -d) is a whole UTF-8 character, matched
   whole in the text. The C's lefteq and righteq are a byte each,
   signed chars, so one outside ASCII never matched a byte of the
   file, and "delim éé" took the two bytes of the first "é".

   What it fixes (decision 11): after the last file, the C's error
   messages name svargv[ifile], past the end of argv: "(null)", or an
   environment string; here they name the last file. The pushback
   buffer grows rather than overrunning, though "pushback overflow"
   still comes where the C's check puts it. *)

IMPORT RoffInput, RoffOut, RoffDiag, RoffReals, RoffStrings, UnixErrors;

CONST
  Eof* = -1;
  Fatal* = TRUE;
  NotFatal* = FALSE;

  Rom* = ORD("1");  (* the roman font; italic and bold are ital, bld *)
  Op* = 80H;  (* in a font: the text ends in an operator *)

  Registers* = 100;  (* troff's registers eqn uses, 11 to 99 *)
  PushbackLimit = 300;  (* pbstr's check *)

TYPE
  String* = RoffStrings.String;
  Strings* = POINTER TO ARRAY OF String;
  Ints = POINTER TO ARRAY OF INTEGER;

  (* an in-line delimiter: a UTF-8 character, or none (len 0) *)
  Delimiter* = RECORD
    len-: INTEGER;  (* its bytes, 0 to 4 *)
    bytes-: ARRAY 5 OF CHAR
  END;

VAR
  progname-: String;
  neqn-: BOOLEAN;  (* neqn, for nroff: heights in whole units, 20 to a half-line *)
  ital-, bld-: INTEGER;  (* the italic and bold fonts: "1" in neqn *)
  dbg*: BOOLEAN;  (* trace the parse in the output *)
  noeqn*: BOOLEAN;  (* -e: leave out the \*(10 that sets an equation *)
  ct*: INTEGER;  (* the top of lp *)
  lp*: Ints;  (* the boxes of piles and matrices *)
  used*: ARRAY Registers OF INTEGER;  (* registers taken *)
  ps*: REAL;  (* the point size *)
  deltaps*: REAL;  (* the change of size for sub and sup *)
  gsize*: REAL;  (* the size each equation begins with *)
  gfont*: INTEGER;  (* the font each equation begins with *)
  ft*: INTEGER;  (* the font *)
  eht*, ebase*: ARRAY Registers OF REAL;  (* each box's height, base *)
  lfont*, rfont*: ARRAY Registers OF INTEGER;  (* its first, last font *)
  eqnreg*: INTEGER;  (* the register the equation is in, or 0 *)
  eqnht*: INTEGER;  (* its height *)
  lefteq-, righteq-: Delimiter;  (* the in-line delimiters *)
  lastchar*: INTEGER;  (* the last byte read from the file *)
  markline*: INTEGER;  (* 1 if the equation has mark or lineup *)
  fromflg*: INTEGER;  (* 1 inside a from, for to *)
  linect*: INTEGER;  (* the line of the file *)
  eqline*: INTEGER;  (* the line the equation began on *)

  files: Strings;  (* svargv's files *)
  ifile: INTEGER;  (* the file read, in files *)
  current: String;  (* its name, or the last one's after the end *)
  in: RoffInput.Reader;  (* it, or NIL after the end *)
  stdin: RoffInput.Reader;

  pushback: String;  (* ibuf: read from the top down *)
  ip: INTEGER;  (* the bytes in pushback *)

(* (int)x, as the C converts a float: toward 0, and a value out of
   range (or NaN) gives INT_MIN, as x86's conversion does *)
PROCEDURE Trunc*(x: REAL): INTEGER;
BEGIN
  IF (x # x) OR (x >= 2147483648.0) OR (x < -2147483648.0) THEN
    RETURN MIN(INTEGER)
  ELSIF x >= 0 THEN RETURN SHORT(ENTIER(x))
  ELSE RETURN -SHORT(ENTIER(-x))
  END
END Trunc;

(* the int a C char holds: signed, as on the reference's hosts *)
PROCEDURE Signed*(ch: CHAR): INTEGER;
BEGIN
  IF ORD(ch) >= 80H THEN RETURN ORD(ch) - 100H ELSE RETURN ORD(ch) END
END Signed;

(* The length of the UTF-8 character at s[i]: 1 if it isn't one, or
   is cut short *)
PROCEDURE Utf8Len*(s-: ARRAY OF CHAR; i: INTEGER): INTEGER;
  VAR c, n, k: INTEGER;
BEGIN
  c := ORD(s[i]);
  IF c >= 0F0H THEN n := 4 ELSIF c >= 0E0H THEN n := 3
  ELSIF c >= 0C0H THEN n := 2 ELSE n := 1
  END;
  k := 1;
  WHILE (k < n) & (i + k < LEN(s)) & (ORD(s[i + k]) DIV 40H = 2) DO
    INC(k)
  END;
  RETURN k
END Utf8Len;

(* The delimiter that begins at s[i], i moved past it: none at the
   string's end *)
PROCEDURE GetDelimiter(s-: ARRAY OF CHAR; VAR i: INTEGER;
    VAR d: Delimiter);
  VAR k: INTEGER;
BEGIN
  IF (i >= LEN(s)) OR (s[i] = 0X) THEN d.len := 0
  ELSE
    d.len := Utf8Len(s, i);
    FOR k := 0 TO d.len - 1 DO d.bytes[k] := s[i + k] END;
    INC(i, d.len)
  END;
  d.bytes[d.len] := 0X
END GetDelimiter;

(* delim's and -d's: the left and right delimiters from s[i ..], or
   none for "off" *)
PROCEDURE SetDelimiters*(s-: ARRAY OF CHAR; i: INTEGER);
BEGIN
  GetDelimiter(s, i, lefteq); GetDelimiter(s, i, righteq);
  IF (lefteq.bytes = "o") & (righteq.bytes = "f") THEN
    lefteq.len := 0; righteq.len := 0;
    lefteq.bytes := ""; righteq.bytes := ""
  END
END SetDelimiters;

(* EM(m, p): m ems at size p, in points *)
PROCEDURE Em*(m, p: REAL): REAL;
BEGIN
  RETURN RoffReals.Single(RoffReals.Single(RoffReals.Single(m * p) * 72) / 72)
END Em;

(* EFFPS(p): the size troff can set, at least 6 *)
PROCEDURE Effps*(p: REAL): REAL;
BEGIN
  IF p >= 6 THEN RETURN p ELSE RETURN 6 END
END Effps;

(* atof(s + i): the number at s[i], 0 if there is none *)
PROCEDURE Atof*(s-: ARRAY OF CHAR; i: LONGINT): LONGREAL;
BEGIN
  RETURN RoffReals.Strtod(s, i)
END Atof;

(* --- output, printf's pieces --- *)

PROCEDURE Str*(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Int*(n: LONGINT);
BEGIN RoffOut.Int(n)
END Int;

(* %c: the low byte of c *)
PROCEDURE Chr*(c: INTEGER);
BEGIN RoffOut.Char(CHR(c MOD 100H))
END Chr;

PROCEDURE Ln*;
BEGIN RoffOut.Ln
END Ln;

(* %g of a float *)
PROCEDURE Real*(x: REAL);
  VAR s: ARRAY 32 OF CHAR;
BEGIN
  RoffReals.G(LONG(x), s); RoffOut.String(s)
END Real;

(* a height or base: eqn's float with %g, neqn's int with %d *)
PROCEDURE Height*(x: REAL);
BEGIN
  IF neqn THEN Int(ENTIER(x)) ELSE Real(x) END
END Height;

(* a height as a distance in troff: eqn's in points ("%gp"), neqn's in
   units ("%du") *)
PROCEDURE Dist*(x: REAL);
BEGIN
  IF neqn THEN Int(ENTIER(x)); Str("u") ELSE Real(x); Str("p") END
END Dist;


PROCEDURE AppendChar(VAR s: ARRAY OF CHAR; VAR k: INTEGER; ch: CHAR);
BEGIN
  s[k] := ch; INC(k); s[k] := 0X
END AppendChar;

PROCEDURE AppendInt(VAR s: ARRAY OF CHAR; VAR k: INTEGER; n: INTEGER);
  VAR d: ARRAY 12 OF CHAR; i: INTEGER; m: LONGINT;
BEGIN
  m := n;
  IF m < 0 THEN AppendChar(s, k, "-"); m := -m END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + m MOD 10); m := m DIV 10; INC(i) UNTIL m = 0;
  WHILE i > 0 DO DEC(i); AppendChar(s, k, d[i]) END
END AppendInt;

(* tsize: a size as \s takes it, "%d" below 40, "(%d" below 100,
   "[%d]" above, for a whole number, and "[%g]" for any other *)
PROCEDURE Tsize*(x: REAL): String;
  VAR i, k: INTEGER; s, g: ARRAY 48 OF CHAR;
BEGIN
  k := 0; s[0] := 0X;
  i := Trunc(x);
  IF i = x THEN
    IF i < 40 THEN AppendInt(s, k, i)
    ELSIF i < 100 THEN AppendChar(s, k, "("); AppendInt(s, k, i)
    ELSE AppendChar(s, k, "["); AppendInt(s, k, i); AppendChar(s, k, "]")
    END
  ELSE
    RoffReals.G(LONG(x), g);
    AppendChar(s, k, "["); i := 0;
    WHILE g[i] # 0X DO AppendChar(s, k, g[i]); INC(i) END;
    AppendChar(s, k, "]")
  END;
  RETURN RoffStrings.New(s)
END Tsize;

(* s's first n bytes, as "%.ns" prints them *)
PROCEDURE Clip*(s-: ARRAY OF CHAR; n: INTEGER): String;
  VAR i: INTEGER; r: String;
BEGIN
  i := 0;
  WHILE (i < n) & (i < LEN(s)) & (s[i] # 0X) DO INC(i) END;
  NEW(r, i + 1);
  r[i] := 0X;
  WHILE i > 0 DO DEC(i); r[i] := s[i] END;
  RETURN r
END Clip;

(* --- messages --- *)

(* error: the message a b c, on standard output (so it shows in what
   troff sets) and standard error, with the file and the lines the
   equation spans; a fatal one ends eqn with 1 *)
PROCEDURE Error*(fatal: BOOLEAN; a-, b-, c-: ARRAY OF CHAR);
BEGIN
  IF fatal THEN Str(progname^); Str(" fatal error: ") END;
  Str(a); Str(b); Str(c);
  Ln; Str("file "); Str(current^); Str(", between lines "); Int(eqline);
  Str(" and "); Int(linect); Ln;
  RoffDiag.Begin;
  IF fatal THEN RoffDiag.String("fatal error: ") END;
  RoffDiag.String(a); RoffDiag.String(b); RoffDiag.String(c);
  RoffDiag.Ln; RoffDiag.String("file "); RoffDiag.String(current^);
  RoffDiag.String(", between lines "); RoffDiag.Int(eqline);
  RoffDiag.String(" and "); RoffDiag.Int(linect); RoffDiag.Ln;
  RoffDiag.End;
  IF fatal THEN RoffDiag.Exit(1) END
END Error;

(* --- input --- *)

(* openinfile: opens files[ifile], "-" standard input *)
PROCEDURE OpenFile;
  VAR err: UnixErrors.Error;
BEGIN
  current := files[ifile];
  IF RoffStrings.Equal(current^, "-") THEN in := stdin
  ELSIF ~RoffInput.Open(current^, in, err) THEN
    in := NIL;
    Error(Fatal, "can't open file ", current^, "")
  END
END OpenFile;

(* setfile's end: the files to read, at least one *)
PROCEDURE SetFiles*(names: Strings);
BEGIN
  linect := 1;
  files := names;
  ifile := 0; OpenFile
END SetFiles;

(* gtc: the next byte, pushed back or read; at the end of a file, the
   next file's, and at the end of the last, Eof *)
PROCEDURE Gtc*(): INTEGER;
  VAR ch: CHAR;
BEGIN
  IF ip > 0 THEN DEC(ip); RETURN Signed(pushback[ip]) END;
  LOOP
    IF (in # NIL) & RoffInput.Read(in, ch) THEN
      lastchar := ORD(ch);
      IF ch = 0AX THEN INC(linect) END;
      RETURN lastchar
    END;
    lastchar := Eof;
    IF ifile + 1 >= LEN(files^) THEN
      IF (in # NIL) & (in # stdin) THEN RoffInput.Close(in) END;
      in := NIL;
      RETURN Eof
    END;
    IF in # stdin THEN RoffInput.Close(in) END;
    INC(ifile); linect := 1; OpenFile
  END
END Gtc;

(* putbak: c pushed back, as the char it is *)
PROCEDURE Putbak*(c: INTEGER);
  VAR b: String; i: INTEGER;
BEGIN
  IF ip = LEN(pushback^) THEN
    NEW(b, 2 * ip);
    FOR i := 0 TO ip - 1 DO b[i] := pushback[i] END;
    pushback := b
  END;
  pushback[ip] := CHR(c MOD 100H); INC(ip)
END Putbak;

(* Whether c, a byte just read, begins d, with the rest of it read: if
   it doesn't, what was read after c is pushed back. With no delimiter,
   a NUL byte is one, as in the C. *)
PROCEDURE At(c: INTEGER; VAR d: Delimiter): BOOLEAN;
  VAR got: ARRAY 4 OF INTEGER; k, saved: INTEGER;
BEGIN
  IF d.len = 0 THEN RETURN c = 0 END;
  IF (c = Eof) OR (c MOD 100H # ORD(d.bytes[0])) THEN RETURN FALSE END;
  saved := lastchar;
  k := 1;
  LOOP
    IF k = d.len THEN RETURN TRUE END;
    got[k] := Gtc();
    IF (got[k] = Eof) OR (got[k] MOD 100H # ORD(d.bytes[k])) THEN EXIT END;
    INC(k)
  END;
  IF got[k] = Eof THEN DEC(k) END;
  WHILE k >= 1 DO Putbak(got[k]); DEC(k) END;
  (* the bytes pushed back are read again, as if never read *)
  lastchar := saved;
  RETURN FALSE
END At;

(* Whether c begins the left delimiter, which is then read whole *)
PROCEDURE AtLeft*(c: INTEGER): BOOLEAN;
BEGIN RETURN At(c, lefteq)
END AtLeft;

(* Whether c begins the right delimiter, which is then read whole *)
PROCEDURE AtRight*(c: INTEGER): BOOLEAN;
BEGIN RETURN At(c, righteq)
END AtRight;

(* The right delimiter pushed back whole, after AtRight *)
PROCEDURE PutbakRight*;
  VAR k: INTEGER;
BEGIN
  IF righteq.len = 0 THEN Putbak(0)
  ELSE
    FOR k := righteq.len - 1 TO 0 BY -1 DO Putbak(ORD(righteq.bytes[k])) END
  END
END PutbakRight;

(* pbstr: s pushed back, to be read again from its start *)
PROCEDURE Pbstr*(s-: ARRAY OF CHAR);
  VAR n: INTEGER;
BEGIN
  n := SHORT(RoffStrings.Length(s));
  IF ip >= PushbackLimit THEN Error(Fatal, "pushback overflow", "", "") END;
  WHILE n > 0 DO DEC(n); Putbak(ORD(s[n])) END
END Pbstr;

(* --- registers and sizes --- *)

(* oalloc: a register free, from 11; each one asked about is counted
   as taken, as the C counts it *)
PROCEDURE Oalloc*(): INTEGER;
  VAR i, u: INTEGER;
BEGIN
  FOR i := 11 TO Registers - 1 DO
    u := used[i]; INC(used[i]);
    IF u = 0 THEN RETURN i END
  END;
  Error(Fatal, "no eqn strings left", "", "");
  RETURN 0
END Oalloc;

PROCEDURE Ofree*(n: INTEGER);
BEGIN
  used[n] := 0
END Ofree;

(* setps: .ps for size p *)
PROCEDURE Setps*(p: REAL);
BEGIN
  Str(".ps "); Real(Effps(p)); Ln
END Setps;

(* nrwid: register n1 set to the width of string n2 at size p *)
PROCEDURE Nrwid*(n1: INTEGER; p: REAL; n2: INTEGER);
  VAR t: String;
BEGIN
  t := Tsize(Effps(p));
  Str(".nr "); Int(n1); Str(" \w'\s"); Str(t^); Str("\*("); Int(n2); Str("'");
  Ln
END Nrwid;

(* init: the start of each equation *)
PROCEDURE Init*;
BEGIN
  ct := 0; ps := gsize; ft := gfont;
  Setps(ps);
  Str(".ft "); Chr(ft); Ln
END Init;

(* the lp stack, grown as it must be (the C's has 512 places and no
   check) *)
PROCEDURE PushLp*(n: INTEGER);
  VAR b: Ints; i: INTEGER;
BEGIN
  IF ct = LEN(lp^) THEN
    NEW(b, 2 * ct);
    FOR i := 0 TO ct - 1 DO b[i] := lp[i] END;
    lp := b
  END;
  lp[ct] := n; INC(ct)
END PushLp;

PROCEDURE SetName*(name-: ARRAY OF CHAR);
BEGIN
  progname := RoffStrings.New(name); RoffDiag.SetName(name)
END SetName;

(* neqn: what the C's NEQN gives, for the program named neqn *)
PROCEDURE SetNeqn*;
BEGIN
  neqn := TRUE; ital := Rom; bld := Rom; gfont := ital
END SetNeqn;

BEGIN
  progname := RoffStrings.New("eqn");
  dbg := FALSE; noeqn := FALSE;
  NEW(lp, 512); ct := 0;
  neqn := FALSE; ital := ORD("2"); bld := ORD("3");
  ps := 0; deltaps := 3; gsize := 10; gfont := ital; ft := 0;
  eqnreg := 0; eqnht := 0; lefteq.len := 0; righteq.len := 0; lastchar := 0;
  markline := 0; fromflg := 0; linect := 0; eqline := 0;
  NEW(files, 1); files[0] := RoffStrings.New("-"); ifile := 0;
  current := files[0]; in := NIL;
  stdin := RoffInput.OpenStdin("-");
  NEW(pushback, 1024); ip := 0
END EqnIo.
