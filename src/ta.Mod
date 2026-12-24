MODULE ta;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* ta: a quick look at troff's ditroff output on a terminal, as troff
   -a gives it: the characters in the order troff sets them, a word
   space as a space, the end of each line as a newline, and pictures
   drawn in dots. Positions are not kept: the text is not placed.
   Between pages, when its standard output is a terminal, it waits for
   a command from the terminal: a newline goes on, "p" or "-n" goes
   back, "n" shows page n again, "o..." sets the pages shown, "!cmd"
   runs a command, "?" lists them, and the end of input stops.

   Ported from heirloom-doctools' troff/troff.d/ta.c (main, outlist,
   in_olist, conv, devcntrl, error, t_init, t_push, t_pop, t_page,
   t_newline, t_text, t_reset, put1s, put1, done, callunix, readch,
   spectab, sget) and draw.c (drawline, drawwig, getstr, drawcirc,
   dist, drawarc, drawellip, conicarc, putdot), at 2e9b0c6, under
   their licence, the CDDL (LICENSE.d/OPENSOLARIS.LICENSE). ta.c's
   header:

	CDDL HEADER START

	The contents of this file are subject to the terms of the
	Common Development and Distribution License, Version 1.0 only
	(the "License").  You may not use this file except in compliance
	with the License.

	You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
	or http://www.opensolaris.org/os/licensing.
	See the License for the specific language governing permissions
	and limitations under the License.

	When distributing Covered Code, include this CDDL HEADER in each
	file and include the License file at usr/src/OPENSOLARIS.LICENSE.
	If applicable, add the following below this CDDL HEADER, with the
	fields enclosed by brackets "[]" replaced with your own identifying
	information: Portions Copyright [yyyy] [name of copyright owner]

	CDDL HEADER END

	Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
	Use is subject to license terms.

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	from OpenSolaris "ta.c	1.10	05/06/08 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	@(#)/usr/ucb/ta.sl	1.8 (gritter) 12/25/06

	University Copyright- Copyright (c) 1982, 1986, 1988
	The Regents of the University of California
	All Rights Reserved

	University Acknowledgment- Portions of this document are derived from
	software developed by the University of California, Berkeley, and its
	contributors.

   draw.c's header is the same CDDL header, with "Copyright 1989 Sun
   Microsystems, Inc.", the AT&T and University copyrights, "from
   OpenSolaris "draw.c	1.5	05/06/08 SMI"" and "Sccsid
   @(#)draw.c	1.3 (gritter) 8/8/05".

   What differs from the C, on purpose (PLAN.md, Phase 16.3;
   docs/user/differences.md):

   - #1b: the commands between pages are read from /dev/tty, not from
     standard error, and only when standard output is a terminal;
     otherwise every page goes out, as with -w. With no terminal to
     read, ta stops, as the C does when it can't read standard error.
   - #2b: an unknown option is an error, with a usage message, exit 2.
   - #3b, #5b: "unknown input character" and "unknown drawing
     function" end with one newline; ta exits with 1 after either.
   - #2b (the second set): "!cmd" runs as /bin/sh -c, its standard
     input the terminal (pounix's SetInputFile).
   - #3a: an "n", "#" or "x" line at the end of the input ends there,
     where the C looped forever.
   - #4b: an empty special character's name prints nothing (the C's
     put1s printed "-" for the first one, its static previ being 0).
   - #6b: -o and "o" take any number of ranges.
   - #7b: "can't open FILE" gives the system's reason.
   - #8b: "-" is standard input wherever it is.
   - #9b: "t" and "D" lines of any length.
   - Decision 11: the state stack checked before it is written; the
     page table, the wiggle's points and the page list grow as they
     need to; a "t" line with no newline, or ending in a backslash or
     a short "\(", ends there; the end of the input after a digit,
     "c", "t" or "D" reads nothing more (the C put byte 255, or used
     the last line again); a number that sscanf or fscanf doesn't find
     is 0 (the C kept the one before); a wiggle with an odd number of
     values ends with a y of 0 (the C crashed); "p-n", going forward
     past the last page seen, is "you can't" (the C read past its
     table).

   draw.c's arithmetic is the C's: its floats are rounded to floats
   (F, through RoffReals.Single) after each operation and its doubles
   to doubles (RoffReals.Double), so the x87 of 32-bit x86 places the
   dots as SSE does, and a conversion to int truncates (CInt). *)

IMPORT S := RoffStrings, RoffArgs, RoffDiag, RoffOut, RoffInput,
  RoffReals, UnixErrors, UnixFiles, UnixTerminals, UnixProcesses;

CONST
  Eof = -1;
  MaxState = 5;  (* the C's MAXSTATE: blocks nested deeper are an error *)
  DX = 10;  (* the step between dots *)
  MaxDots = 32000;  (* the most dots in an object, but a level line *)
  Dot = ".";
  NoTty = -2;  (* tty's value once /dev/tty can't be opened *)
  CmdLen = 1024;  (* the C's buffer for a command between pages *)

TYPE
  (* An input, kept whole as it is read, so a page can be read again:
     pos is ftell's, and setting it fseek's *)
  Source = POINTER TO SourceDesc;
  SourceDesc = RECORD
    r: RoffInput.Reader;
    buf: S.String;  (* buf[len] is always 0X, so Strtol stops there *)
    len, pos: LONGINT;
    stdin: BOOLEAN  (* the C's fp == stdin: no going back *)
  END;

  State = RECORD hpos, vpos, horig, vorig: INTEGER END;
  Ints = POINTER TO ARRAY OF INTEGER;
  Longs = POINTER TO ARRAY OF LONGINT;

VAR
  output: BOOLEAN;  (* whether characters are written *)
  olist: Ints;  (* the pages to show, pairs of first and last *)
  nolist: LONGINT;  (* the numbers in olist; 0 shows every page *)
  dbg: INTEGER;
  nowait: BOOLEAN;  (* -w *)
  wait: BOOLEAN;  (* whether to wait between pages *)
  hpos, vpos: INTEGER;  (* where the next character goes *)
  horig, vorig: INTEGER;  (* the origin of the current block *)
  state: ARRAY MaxState OF State;
  depth: INTEGER;  (* the blocks pushed *)
  np, npmax: LONGINT;  (* the pages seen, and the most there have been *)
  pgnum: Ints;  (* their numbers *)
  pgadr: Longs;  (* pgadr[i], where the page after pgnum[i-1] begins *)
  src: Source;
  stdinReader: RoffInput.Reader;
  tty: LONGINT;  (* /dev/tty, -1 until it is opened, or NoTty *)

(* --- input --- *)

PROCEDURE NewSource(r: RoffInput.Reader; stdin: BOOLEAN): Source;
  VAR s: Source;
BEGIN
  NEW(s); s.r := r; NEW(s.buf, 4096); s.buf[0] := 0X;
  s.len := 0; s.pos := 0; s.stdin := stdin;
  RETURN s
END NewSource;

(* The next byte, 0 .. 255, or Eof: getc *)
PROCEDURE Get(s: Source): INTEGER;
  VAR ch: CHAR; b: S.String; i: LONGINT;
BEGIN
  IF s.pos = s.len THEN
    IF ~RoffInput.Read(s.r, ch) THEN RETURN Eof END;
    IF s.len + 1 = LEN(s.buf^) THEN
      NEW(b, 2 * LEN(s.buf^));
      FOR i := 0 TO s.len - 1 DO b[i] := s.buf[i] END;
      s.buf := b
    END;
    s.buf[s.len] := ch; INC(s.len); s.buf[s.len] := 0X
  END;
  ch := s.buf[s.pos]; INC(s.pos);
  RETURN ORD(ch)
END Get;

(* Gives back c, the byte Get gave last: ungetc. Eof is not given
   back. *)
PROCEDURE Unget(s: Source; c: INTEGER);
BEGIN
  IF c # Eof THEN DEC(s.pos) END
END Unget;

(* isspace in the C locale; Eof is not *)
PROCEDURE IsSpace(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c = ORD(" ")) OR (c >= 9) & (c <= 13)
END IsSpace;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* fscanf's %d: blanks, an optional sign and decimal digits, as an int
   (RoffStrings.Strtol); the byte after them is given back. 0 if there
   are no digits (decision 11: the C kept the number before). *)
PROCEDURE ScanInt(s: Source): INTEGER;
  VAR c: INTEGER; start: LONGINT;
BEGIN
  REPEAT c := Get(s) UNTIL ~IsSpace(c);
  Unget(s, c); start := s.pos;
  c := Get(s);
  IF (c = ORD("-")) OR (c = ORD("+")) THEN c := Get(s) END;
  IF ~IsDigit(c) THEN Unget(s, c); RETURN 0 END;
  REPEAT c := Get(s) UNTIL ~IsDigit(c);
  Unget(s, c);
  RETURN S.Strtol(s.buf^, start)
END ScanInt;

(* fscanf's %f, read and dropped, as setsize drops it: blanks, then a
   decimal numeral, as RoffScan.Real reads one *)
PROCEDURE ScanReal(s: Source);
  VAR c, e, sign: INTEGER; digits: LONGINT;
BEGIN
  REPEAT c := Get(s) UNTIL ~IsSpace(c);
  digits := 0;
  IF (c = ORD("-")) OR (c = ORD("+")) THEN c := Get(s) END;
  WHILE IsDigit(c) DO INC(digits); c := Get(s) END;
  IF c = ORD(".") THEN
    c := Get(s);
    WHILE IsDigit(c) DO INC(digits); c := Get(s) END
  END;
  IF digits = 0 THEN Unget(s, c); RETURN END;
  IF (c = ORD("e")) OR (c = ORD("E")) THEN
    e := c; c := Get(s); sign := Eof;
    IF (c = ORD("-")) OR (c = ORD("+")) THEN sign := c; c := Get(s) END;
    IF IsDigit(c) THEN
      REPEAT c := Get(s) UNTIL ~IsDigit(c)
    ELSE
      Unget(s, c); Unget(s, sign); c := e
    END
  END;
  Unget(s, c)
END ScanReal;

(* s.buf[from .. to-1] as a string *)
PROCEDURE Copy(s: Source; from, to: LONGINT): S.String;
  VAR w: S.String; i: LONGINT;
BEGIN
  NEW(w, to - from + 1);
  FOR i := from TO to - 1 DO w[i - from] := s.buf[i] END;
  w[to - from] := 0X;
  RETURN w
END Copy;

(* sget: blanks, then the bytes up to the next blank or the end, the
   blank given back; "" at the end *)
PROCEDURE Word(s: Source): S.String;
  VAR c: INTEGER; start: LONGINT;
BEGIN
  REPEAT c := Get(s) UNTIL ~IsSpace(c);
  Unget(s, c); start := s.pos;
  REPEAT c := Get(s) UNTIL (c = Eof) OR IsSpace(c);
  Unget(s, c);
  RETURN Copy(s, start, s.pos)
END Word;

(* fgets, with no limit (#9b): the rest of the line, its newline too
   if it has one, in line[0 .. len-1]; FALSE at the end *)
PROCEDURE ReadLine(s: Source; VAR line: S.String; VAR len: LONGINT): BOOLEAN;
  VAR c: INTEGER; start: LONGINT;
BEGIN
  start := s.pos;
  REPEAT c := Get(s) UNTIL (c = Eof) OR (c = 0AH);
  len := s.pos - start;
  line := Copy(s, start, s.pos);
  RETURN len > 0
END ReadLine;

(* Reads past the next newline, or to the end (#3a) *)
PROCEDURE SkipLine(s: Source);
  VAR c: INTEGER;
BEGIN
  REPEAT c := Get(s) UNTIL (c = Eof) OR (c = 0AH)
END SkipLine;

(* --- output --- *)

PROCEDURE Put1(ch: CHAR);
BEGIN
  IF output THEN RoffOut.Char(ch) END
END Put1;

(* put1s: what spectab gives for the special character name, up to
   its first 0X; nothing for the others, and for "" (#4b) *)
PROCEDURE Put1s(name-: ARRAY OF CHAR);
  VAR c: CHAR;
BEGIN
  IF output & (LEN(name) >= 3) & (name[0] # 0X) & (name[1] # 0X)
      & (name[2] = 0X) THEN
    c := 0X;
    CASE name[0] OF
    | "e": IF (name[1] = "m") OR (name[1] = "n") THEN c := "-" END
    | "h": IF name[1] = "y" THEN c := "-" END
    | "r": IF name[1] = "u" THEN c := "_" END
    | "l": IF name[1] = "." THEN c := "." END
    | "b": IF name[1] = "r" THEN c := "|" END
    | "v": IF name[1] = "r" THEN c := "|" END
    | "f": IF name[1] = "m" THEN c := "'" END
    | "o": IF name[1] = "r" THEN c := "|" END
    ELSE
    END;
    IF c # 0X THEN RoffOut.Char(c) END
  END
END Put1s;

(* n right-aligned in width columns, as %3d *)
PROCEDURE PutInt(n: INTEGER; width: INTEGER);
  VAR d: ARRAY 16 OF CHAR; i: INTEGER; v: LONGINT;
BEGIN
  v := n; i := 0;
  IF v < 0 THEN v := -v END;
  REPEAT d[i] := CHR(ORD("0") + SHORT(v MOD 10)); INC(i); v := v DIV 10 UNTIL v = 0;
  IF n < 0 THEN d[i] := "-"; INC(i) END;
  WHILE width > i DO RoffOut.Char(" "); DEC(width) END;
  WHILE i > 0 DO DEC(i); RoffOut.Char(d[i]) END
END PutInt;

(* A line to standard error, as fputs gives it *)
PROCEDURE Say(s-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String(s); RoffDiag.Ln; RoffDiag.End
END Say;

(* A line of "?"'s help: cmd, a tab, what it does *)
PROCEDURE Help(cmd-, what-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String(cmd); RoffDiag.Char(9X);
  RoffDiag.String(what); RoffDiag.Ln; RoffDiag.End
END Help;

(* done: writes out what is left and ends *)
PROCEDURE Done;
BEGIN
  RoffDiag.Exit(0)
END Done;

(* error(FATAL, ...): ends the message begun with RoffDiag.Begin *)
PROCEDURE Fatal;
BEGIN
  RoffDiag.Ln; RoffDiag.End; RoffDiag.Exit(1)
END Fatal;

(* --- the page list --- *)

PROCEDURE PutOlist(n: INTEGER);
  VAR b: Ints; i: LONGINT;
BEGIN
  IF nolist = LEN(olist^) THEN
    NEW(b, 2 * LEN(olist^));
    FOR i := 0 TO nolist - 1 DO b[i] := olist[i] END;
    olist := b
  END;
  olist[nolist] := n; INC(nolist)
END PutOlist;

(* outlist: the pages to show, from s[i]: n, n-m, -m (to m) and n-
   (from n), each followed by any one byte; with -d, each range on
   standard output *)
PROCEDURE Outlist(s-: ARRAY OF CHAR; i: LONGINT);
  VAR n1, n2: INTEGER; j: LONGINT;

  PROCEDURE Digit(i: LONGINT): BOOLEAN;
  BEGIN RETURN (i < LEN(s)) & (s[i] >= "0") & (s[i] <= "9")
  END Digit;

BEGIN
  nolist := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    n1 := 0;
    IF Digit(i) THEN
      REPEAT n1 := 10 * n1 + ORD(s[i]) - ORD("0"); INC(i) UNTIL ~Digit(i)
    ELSE
      n1 := -9999
    END;
    n2 := n1;
    IF s[i] = "-" THEN
      INC(i); n2 := 0;
      IF Digit(i) THEN
        REPEAT n2 := 10 * n2 + ORD(s[i]) - ORD("0"); INC(i) UNTIL ~Digit(i)
      ELSE
        n2 := 9999
      END
    END;
    PutOlist(n1); PutOlist(n2);
    IF (i < LEN(s)) & (s[i] # 0X) THEN INC(i) END
  END;
  IF dbg # 0 THEN
    j := 0;
    WHILE j < nolist DO
      PutInt(olist[j], 3); RoffOut.Char(" "); PutInt(olist[j + 1], 3);
      RoffOut.Ln; INC(j, 2)
    END
  END
END Outlist;

(* in_olist: whether page n is to be shown *)
PROCEDURE InOlist(n: INTEGER): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF nolist = 0 THEN RETURN TRUE END;
  i := 0;
  WHILE i < nolist DO
    IF (n >= olist[i]) & (n <= olist[i + 1]) THEN RETURN TRUE END;
    INC(i, 2)
  END;
  RETURN FALSE
END InOlist;

(* --- the device --- *)

(* t_init *)
PROCEDURE Init;
BEGIN
  RoffOut.Flush; hpos := 0; vpos := 0
END Init;

(* t_push: begins a block, its origin here *)
PROCEDURE Push;
BEGIN
  IF depth = MaxState THEN
    RoffDiag.Begin; RoffDiag.String("{ nested too deep"); Fatal
  END;
  state[depth].horig := horig; state[depth].vorig := vorig;
  state[depth].hpos := hpos; state[depth].vpos := vpos;
  INC(depth);
  horig := hpos; vorig := vpos;
  hpos := 0; vpos := 0
END Push;

(* t_pop *)
PROCEDURE Pop;
BEGIN
  IF depth = 0 THEN RoffDiag.Begin; RoffDiag.String("extra }"); Fatal END;
  DEC(depth);
  hpos := state[depth].hpos; vpos := state[depth].vpos;
  horig := state[depth].horig; vorig := state[depth].vorig
END Pop;

(* t_newline *)
PROCEDURE Newline;
BEGIN
  IF output THEN RoffOut.Ln END;
  hpos := 0
END Newline;

(* t_text: a "t" line's text, to its newline or its end (decision
   11), with \\ and \e a backslash and \(xy a special character *)
PROCEDURE Text(line: S.String; len: LONGINT);
  VAR i, k: LONGINT; c: CHAR; name: ARRAY 3 OF CHAR;
BEGIN
  IF ~output THEN RETURN END;
  i := 0;
  WHILE (i < len) & (line[i] # 0AX) DO
    c := line[i]; INC(i);
    IF c = "\" THEN
      IF (i = len) OR (line[i] = 0AX) THEN RETURN END;
      c := line[i]; INC(i);
      IF (c = "\") OR (c = "e") THEN
        Put1("\")
      ELSIF c = "(" THEN
        k := 0;
        WHILE (k < 2) & (i < len) & (line[i] # 0AX) DO
          name[k] := line[i]; INC(k); INC(i)
        END;
        name[k] := 0X;
        Put1s(name)
      END
    ELSE
      Put1(c)
    END
  END
END Text;

(* --- the commands between pages --- *)

(* readch, from the terminal (#1b); 0X at its end, or if there is
   none *)
PROCEDURE ReadCh(): CHAR;
  VAR b: ARRAY 1 OF CHAR; n: LONGINT; err: UnixErrors.Error;
BEGIN
  IF tty = -1 THEN
    IF ~UnixFiles.OpenRead("/dev/tty", {}, tty, err) THEN tty := NoTty END
  END;
  IF (tty = NoTty) OR ~UnixFiles.Read(tty, b, 0, 1, n, err) OR (n < 1) THEN
    RETURN 0X
  END;
  RETURN b[0]
END ReadCh;

(* callunix: runs line through the shell, its input the terminal *)
PROCEDURE CallUnix(VAR buf: ARRAY OF CHAR);
  VAR cmd: UnixProcesses.Command; p: UnixProcesses.Process;
    err: UnixErrors.Error; line: S.String; i, n: LONGINT;
BEGIN
  n := 0;
  WHILE buf[n + 1] # 0X DO INC(n) END;
  NEW(line, n + 1);
  FOR i := 0 TO n - 1 DO line[i] := buf[i + 1] END;
  line[n] := 0X;
  cmd := UnixProcesses.NewCommand("/bin/sh");
  UnixProcesses.Add(cmd, "-c"); UnixProcesses.Add(cmd, line^);
  UnixProcesses.SetInputFile(cmd, tty);
  IF UnixProcesses.Start(cmd, p, err) THEN
    UnixProcesses.IgnoreInterrupts;
    IF UnixProcesses.Wait(p, err) THEN END;
    UnixProcesses.RestoreInterrupts
  END
END CallUnix;

(* Grows pgnum and pgadr to hold np *)
PROCEDURE RoomForPage;
  VAR a: Ints; b: Longs; i: LONGINT;
BEGIN
  IF np + 1 >= LEN(pgadr^) THEN
    NEW(a, 2 * LEN(pgnum^)); NEW(b, 2 * LEN(pgadr^));
    FOR i := 0 TO LEN(pgnum^) - 1 DO a[i] := pgnum[i]; b[i] := pgadr[i] END;
    pgnum := a; pgadr := b
  END
END RoomForPage;

(* Goes back to the page after pgnum[np-1], showing it *)
PROCEDURE Again;
BEGIN
  src.pos := pgadr[np]; output := TRUE; Init
END Again;

(* t_page: page n begins; once a page has been shown, waits for a
   command if it is to *)
PROCEDURE Page(n: INTEGER);
  VAR buf: ARRAY CmdLen OF CHAR; i: LONGINT; m: INTEGER;
BEGIN
  RoomForPage;
  pgnum[np] := n; INC(np); pgadr[np] := src.pos;
  IF np > npmax THEN npmax := np END;
  IF ~output THEN output := InOlist(n); Init; RETURN END;
  RoffOut.Flush;
  IF ~wait THEN output := InOlist(n); RETURN END;
  LOOP
    i := 0;
    LOOP
      buf[i] := ReadCh();
      IF buf[i] = 0X THEN EXIT END;
      INC(i);
      IF (buf[i - 1] = 0AX) OR (i >= CmdLen - 1) THEN EXIT END
    END;
    buf[i] := 0X;
    CASE buf[0] OF
    | 0X: Done
    | 0AX: output := InOlist(n); Init; RETURN
    | "!": CallUnix(buf); Say("!")
    | "e", "w", "a":  (* erase, wait for more, aspect: no terminal uses them *)
    | "-", "p":
      m := S.Atoi(buf, 1) + 1;
      IF src.stdin THEN Say("you can't; it's not a file")
      ELSIF np - m <= 0 THEN Say("too far back")
      ELSIF np - m > npmax THEN Say("you can't")
      ELSE np := np - m; Again; RETURN
      END
    | "0" .. "9":
      m := S.Atoi(buf, 0);
      i := 0;
      WHILE (i < npmax) & (pgnum[i] # m) DO INC(i) END;
      IF (i >= npmax) OR src.stdin THEN Say("you can't")
      ELSE np := i + 1; Again; RETURN
      END
    | "o": Outlist(buf, 1); output := FALSE; Init; RETURN
    | "?":
      Help("!cmd", "unix cmd");
      Help("p", "print this page again");
      Help("-n", "go back n pages");
      Help("n", "print page n (previously printed)");
      Help("o...", "set the -o output list to ...");
      Help("en", "n=0 -> don't erase; n=1 -> erase");
      Help("an", "sets aspect ratio to n")
    ELSE
      Say("?")
    END
  END
END Page;

(* --- drawing --- *)

(* A float's value: x rounded to 24 bits, as the C stores a float *)
PROCEDURE F(x: LONGREAL): LONGREAL;
BEGIN
  RETURN RoffReals.Single(SHORT(x))
END F;

PROCEDURE D(x: LONGREAL): LONGREAL;
BEGIN
  RETURN RoffReals.Double(x)
END D;

(* (int) x: truncated toward 0, INT_MIN when out of range or NaN, as
   x86's conversion gives it *)
PROCEDURE CInt(x: LONGREAL): INTEGER;
BEGIN
  IF (x > -2147483649.0D0) & (x < 2147483648.0D0) THEN
    IF x < 0 THEN RETURN -SHORT(ENTIER(-x)) ELSE RETURN SHORT(ENTIER(x)) END
  END;
  RETURN MIN(INTEGER)
END CInt;

(* a / b in C, truncated toward 0; b > 0 *)
PROCEDURE Quot(a, b: INTEGER): INTEGER;
  VAR x: LONGINT;
BEGIN
  x := a;
  IF x < 0 THEN RETURN SHORT(-((-x) DIV b)) END;
  RETURN SHORT(x DIV b)
END Quot;

(* abs, as the C's macro: -INT_MIN stays INT_MIN *)
PROCEDURE Abs(n: INTEGER): INTEGER;
BEGIN
  IF n >= 0 THEN RETURN n END;
  RETURN -n
END Abs;

PROCEDURE Sgn(n: INTEGER): INTEGER;
BEGIN
  IF n > 0 THEN RETURN 1 ELSIF n < 0 THEN RETURN -1 END;
  RETURN 0
END Sgn;

PROCEDURE Min(a, b: INTEGER): INTEGER;
BEGIN
  IF a < b THEN RETURN a END;
  RETURN b
END Min;

(* sqr: (long)x * x *)
PROCEDURE Sqr(x: INTEGER): LONGINT;
BEGIN
  RETURN LONG(x) * x
END Sqr;

PROCEDURE ["C", "sqrt"] CSqrt(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "sin"] CSin(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "cos"] CCos(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "atan2"] CAtan2(y, x: LONGREAL): LONGREAL;

(* n dots *)
PROCEDURE Dots(n: INTEGER);
  VAR i: INTEGER;
BEGIN
  IF output THEN
    FOR i := 1 TO n DO RoffOut.Char(Dot) END
  END
END Dots;

(* drawline: a dot every DX units from here by dx, dy. Where the dots
   go is not shown, so only their number and the end are reckoned. *)
PROCEDURE DrawLine(dx, dy: INTEGER);
  VAR xd, yd, ohpos, ovpos: INTEGER;
BEGIN
  ohpos := hpos; ovpos := vpos;
  xd := Quot(dx, DX); yd := Quot(dy, DX);
  IF xd = 0 THEN
    Dots(Min(Abs(yd), MaxDots));
    vpos := ovpos + dy
  ELSIF yd = 0 THEN
    Dots(Abs(xd));  (* not limited, in the C *)
    hpos := ohpos + dx
  ELSE
    IF Abs(xd) > Abs(yd) THEN Dots(Min(Abs(xd), MaxDots))
    ELSE Dots(Min(Abs(yd), MaxDots))
    END;
    hpos := ohpos + dx; vpos := ovpos + dy
  END
END DrawLine;

(* dist: the distance from x1, y1 to x2, y2, rounded *)
PROCEDURE Dist(x1, y1, x2, y2: INTEGER): INTEGER;
  VAR dx, dy: LONGREAL;
BEGIN
  dx := F(x2 - x1); dy := F(y2 - y1);
  RETURN CInt(D(CSqrt(F(F(dx * dx) + F(dy * dy))) + 0.5D0))
END Dist;

PROCEDURE Grow(VAR a: Ints; n: LONGINT);
  VAR b: Ints; i: LONGINT;
BEGIN
  IF n >= LEN(a^) THEN
    NEW(b, 2 * n);
    FOR i := 0 TO LEN(a^) - 1 DO b[i] := a[i] END;
    a := b
  END
END Grow;

(* getstr: the next word of line[p ..], between blanks, tabs and
   newlines, in w; FALSE at the end or a 0X *)
PROCEDURE GetStr(line: S.String; len: LONGINT; VAR p: LONGINT;
    VAR w: S.String): BOOLEAN;
  VAR start, i: LONGINT;

  PROCEDURE Sep(c: CHAR): BOOLEAN;
  BEGIN RETURN (c = " ") OR (c = 9X) OR (c = 0AX)
  END Sep;

BEGIN
  WHILE (p < len) & Sep(line[p]) DO INC(p) END;
  IF (p = len) OR (line[p] = 0X) THEN RETURN FALSE END;
  start := p;
  WHILE (p < len) & ~Sep(line[p]) & (line[p] # 0X) DO INC(p) END;
  NEW(w, p - start + 1);
  FOR i := start TO p - 1 DO w[i - start] := line[i] END;
  w[p - start] := 0X;
  RETURN TRUE
END GetStr;

(* drawwig: a B-spline through the points from here by each x, y of
   line[p ..], all of them (#9b), a missing last y 0 (decision 11) *)
PROCEDURE DrawWig(line: S.String; len, p: LONGINT);
  VAR x, y: Ints; n, i: LONGINT; j, numdots, xp, yp, pxp, pyp: INTEGER;
    w, t1, t2, t3: LONGREAL; tok: S.String;
BEGIN
  NEW(x, 64); NEW(y, 64);
  n := 2;
  WHILE GetStr(line, len, p, tok) DO
    Grow(x, n + 1); Grow(y, n + 1);
    x[n] := S.Atoi(tok^, 0);
    IF GetStr(line, len, p, tok) THEN y[n] := S.Atoi(tok^, 0)
    ELSE y[n] := 0; p := len
    END;
    INC(n)
  END;
  Grow(x, n + 1); Grow(y, n + 1);
  x[0] := hpos; x[1] := hpos; y[0] := vpos; y[1] := vpos;
  FOR i := 1 TO n - 2 DO
    x[i + 1] := x[i + 1] + x[i]; y[i + 1] := y[i + 1] + y[i]
  END;
  x[n] := x[n - 1]; y[n] := y[n - 1];
  pxp := -9999; pyp := -9999;
  FOR i := 0 TO n - 2 DO
    numdots := Quot(Dist(x[i], y[i], x[i + 1], y[i + 1])
      + Dist(x[i + 1], y[i + 1], x[i + 2], y[i + 2]), 2);
    numdots := Min(Quot(numdots, DX), MaxDots);
    FOR j := 0 TO numdots - 1 DO
      w := F(F(j) / F(numdots));
      t1 := F(0.5D0 * w * w);
      w := F(w - 0.5D0);
      t2 := F(0.75D0 - F(w * w));
      w := F(w - 0.5D0);
      t3 := F(0.5D0 * w * w);
      xp := CInt(D(F(F(F(t1 * F(x[i + 2])) + F(t2 * F(x[i + 1])))
        + F(t3 * F(x[i]))) + 0.5D0));
      yp := CInt(D(F(F(F(t1 * F(y[i + 2])) + F(t2 * F(y[i + 1])))
        + F(t3 * F(y[i]))) + 0.5D0));
      IF (xp # pxp) OR (yp # pyp) THEN
        hpos := xp; vpos := yp; Put1(Dot);
        pxp := xp; pyp := yp
      END
    END
  END
END DrawWig;

(* putdot: a dot at x, -y *)
PROCEDURE PutDot(x, y: INTEGER);
BEGIN
  hpos := x; vpos := vpos + (-vpos - y);
  Put1(Dot)
END PutDot;

(* conicarc: an arc of the ellipse of axes a, b centred at x, y,
   counter-clockwise from x0, y0 to x1, y1, y upward, by Bresenham's
   circle (CACM, February 1977, pp. 102-3), Chris Van Wyk's *)
PROCEDURE ConicArc(x, y, x0, y0, x1, y1, a, b: INTEGER);
  VAR dotcount, delta: LONGINT;
    xs, ys, xt, yt, Xs, Ys, qs, Xt, Yt, qt, M1x, M1y, M2x, M2y, M3x, M3y,
    Q, move, Xc, Yc, ox1, oy1, T: INTEGER;
    xc, yc, radius, slope, xstep, ystep: LONGREAL;
BEGIN
  dotcount := 0;
  ox1 := x1; oy1 := y1;
  IF a # b THEN  (* an ellipse's arc: still a circle's, stretched *)
    IF a > b THEN
      xstep := F(F(a) / F(b)); ystep := 1; radius := F(b)
    ELSE
      xstep := 1; ystep := F(F(b) / F(a)); radius := F(a)
    END
  ELSE  (* a circle's, its radius from the centre to the start *)
    xstep := 1; ystep := 1;
    radius := F(CSqrt(F(Sqr(x0 - x) + Sqr(y0 - y))))
  END;
  xc := F(x0); yc := F(y0);
  (* the start and the end, put on the circle at their angles *)
  slope := F(CAtan2(y0 - y, x0 - x));
  IF (slope = 0) & (x0 < x) THEN slope := F(3.14159265D0) END;
  x0 := CInt(D(D(x + D(radius * CCos(slope))) + 0.5D0));
  y0 := CInt(D(D(y + D(radius * CSin(slope))) + 0.5D0));
  slope := F(CAtan2(y1 - y, x1 - x));
  IF (slope = 0) & (x1 < x) THEN slope := F(3.14159265D0) END;
  x1 := CInt(D(D(x + D(radius * CCos(slope))) + 0.5D0));
  y1 := CInt(D(D(y + D(radius * CSin(slope))) + 0.5D0));
  (* centred at 0 *)
  xs := x0 - x; ys := y0 - y;
  xt := x1 - x; yt := y1 - y;
  (* in the first quadrant *)
  IF xs < 0 THEN
    IF ys < 0 THEN
      Xs := Abs(ys); Ys := Abs(xs); qs := 3;
      M1x := 0; M1y := -1; M2x := 1; M2y := -1; M3x := 1; M3y := 0
    ELSE
      Xs := Abs(xs); Ys := Abs(ys); qs := 2;
      M1x := -1; M1y := 0; M2x := -1; M2y := -1; M3x := 0; M3y := -1
    END
  ELSIF ys < 0 THEN
    Xs := Abs(xs); Ys := Abs(ys); qs := 0;
    M1x := 1; M1y := 0; M2x := 1; M2y := 1; M3x := 0; M3y := 1
  ELSE
    Xs := Abs(ys); Ys := Abs(xs); qs := 1;
    M1x := 0; M1y := 1; M2x := -1; M2y := 1; M3x := -1; M3y := 0
  END;
  Xc := Xs; Yc := Ys;
  IF xt < 0 THEN
    IF yt < 0 THEN Xt := Abs(yt); Yt := Abs(xt); qt := 3
    ELSE Xt := Abs(xt); Yt := Abs(yt); qt := 2
    END
  ELSIF yt < 0 THEN Xt := Abs(xt); Yt := Abs(yt); qt := 0
  ELSE Xt := Abs(yt); Yt := Abs(xt); qt := 1
  END;
  (* the quadrants crossed *)
  IF ((4 + qt - qs) MOD 4 = 0) & (Xt <= Xs) & (Yt >= Ys) THEN Q := 3
  ELSE Q := (4 + qt - qs) MOD 4 - 1
  END;
  (* the first decision difference *)
  delta := Sqr(Xs + 1) + Sqr(Ys - 1) - Sqr(xs) - Sqr(ys);
  WHILE (Q >= 0) OR (Q > -2) & (Xt > Xc) & (Yt < Yc) DO
    IF dotcount MOD DX = 0 THEN PutDot(CInt(xc), CInt(yc)) END;
    INC(dotcount);
    IF Yc <= 0 THEN  (* the C's Yc < 0.5: the next quadrant *)
      Xs := 0; Xc := 0;
      Yc := CInt(CSqrt(F(Sqr(xs) + Sqr(ys)))); Ys := Yc;
      delta := Sqr(Xs + 1) + Sqr(Ys - 1) - Sqr(xs) - Sqr(ys);
      DEC(Q);
      M1x := M3x; M1y := M3y;
      T := M2y; M2y := M2x; M2x := -T;
      T := M3y; M3y := M3x; M3x := -T
    ELSE
      IF delta <= 0 THEN
        IF 2 * delta + LONG(2 * Yc) - 1 <= 0 THEN move := 1 ELSE move := 2 END
      ELSIF 2 * delta - LONG(2 * Xc) - 1 <= 0 THEN move := 2
      ELSE move := 3
      END;
      IF move = 1 THEN
        INC(Xc); delta := delta + LONG(2 * Xc + 1);
        xc := F(xc + F(M1x * xstep)); yc := F(yc + F(M1y * ystep))
      ELSIF move = 2 THEN
        INC(Xc); DEC(Yc); delta := delta + LONG(2 * Xc - 2 * Yc + 2);
        xc := F(xc + F(M2x * xstep)); yc := F(yc + F(M2y * ystep))
      ELSE
        DEC(Yc); delta := delta - LONG(2 * Yc + 1);
        xc := F(xc + F(M3x * xstep)); yc := F(yc + F(M3y * ystep))
      END
    END
  END;
  DrawLine(CInt(xc) - ox1, CInt(yc) - oy1)
END ConicArc;

(* drawcirc: a circle of diameter d, its left side here *)
PROCEDURE DrawCirc(d: INTEGER);
  VAR xc, yc: INTEGER;
BEGIN
  xc := hpos; yc := vpos;
  ConicArc(hpos + Quot(d, 2), -vpos, hpos, -vpos, hpos, -vpos,
    Quot(d, 2), Quot(d, 2));
  hpos := xc + d; vpos := yc
END DrawCirc;

(* drawellip: an ellipse of axes a, b, its left side here *)
PROCEDURE DrawEllip(a, b: INTEGER);
  VAR xc, yc: INTEGER;
BEGIN
  xc := hpos; yc := vpos;
  ConicArc(hpos + Quot(a, 2), -vpos, hpos, -vpos, hpos, -vpos,
    Quot(a, 2), Quot(b, 2));
  hpos := xc + a; vpos := yc
END DrawEllip;

(* drawarc: counter-clockwise from here, about the centre dx1, dy1
   from here, to dx2, dy2 from the centre *)
PROCEDURE DrawArc(dx1, dy1, dx2, dy2: INTEGER);
  VAR x0, y0, x2, y2, r: INTEGER;
BEGIN
  x0 := hpos + dx1; y0 := vpos + dy1;
  x2 := x0 + dx2; y2 := y0 + dy2;
  r := CInt(D(CSqrt(F(F(F(dx1) * F(dx1)) + F(F(dy1) * F(dy1)))) + 0.5D0));
  ConicArc(x0, -y0, hpos, -vpos, x2, -y2, r, r)
END DrawArc;

(* sscanf(&line[p], "%d %d ..."): up to count numbers in v; those not
   found are 0 (decision 11) *)
PROCEDURE ScanInts(line: S.String; p: LONGINT; count: INTEGER;
    VAR v: ARRAY OF INTEGER);
  VAR k: INTEGER; q: LONGINT;
BEGIN
  FOR k := 0 TO count - 1 DO v[k] := 0 END;
  k := 0;
  LOOP
    IF k = count THEN EXIT END;
    q := p; v[k] := S.Strtol(line^, q);
    IF q = p THEN v[k] := 0; EXIT END;
    p := q; INC(k)
  END
END ScanInts;

(* A "D" line, its rest in line[0 .. len-1] *)
PROCEDURE Draw(line: S.String; len: LONGINT);
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT;
BEGIN
  IF len = 0 THEN line := S.New("") END;
  CASE line[0] OF
  | "l": ScanInts(line, 1, 2, v); DrawLine(v[0], v[1])
  | "c": ScanInts(line, 1, 1, v); DrawCirc(v[0])
  | "e": ScanInts(line, 1, 2, v); DrawEllip(v[0], v[1])
  | "a": ScanInts(line, 1, 4, v); DrawArc(v[0], v[1], v[2], v[3])
  | "~": DrawWig(line, len, 1)
  ELSE
    (* #5b: the line without its newline, as %s gives it *)
    IF (len > 0) & (line[len - 1] = 0AX) THEN line[len - 1] := 0X END;
    RoffDiag.Begin; RoffDiag.String("unknown drawing function ");
    i := 0;
    WHILE (i < LEN(line^)) & (line[i] # 0X) DO RoffDiag.Char(line[i]); INC(i) END;
    Fatal
  END
END Draw;

(* devcntrl: an "x" line *)
PROCEDURE DevCntrl(s: Source);
  VAR w: S.String; n: INTEGER;
BEGIN
  w := Word(s);
  CASE w[0] OF
  | "i": Init
  | "T": w := Word(s)
  | "p": output := TRUE; RoffOut.Flush  (* t_reset('p') *)
  | "s": output := TRUE; RoffOut.Flush; Page(9999)  (* t_reset('s') *)
  | "r": n := ScanInt(s)
  | "f": n := ScanInt(s); w := Word(s)
  ELSE
  END;
  SkipLine(s)
END DevCntrl;

(* conv: the ditroff of s *)
PROCEDURE Conv(s: Source);
  VAR c, c1, k: INTEGER; ch: CHAR; line, w: S.String; len: LONGINT;
BEGIN
  src := s;
  np := 0; npmax := 0;
  LOOP
    c := Get(s);
    IF c = Eof THEN EXIT END;
    ch := CHR(c);
    CASE ch OF
    | 0AX, " ", 0X:  (* noise *)
    | "{": Push
    | "}": Pop
    | "0" .. "9":  (* two digits of motion, then a character *)
      c1 := Get(s);
      hpos := hpos + (c - ORD("0")) * 10 + c1 - ORD("0");
      c1 := Get(s);
      IF c1 # Eof THEN Put1(CHR(c1)) END
    | "c":
      c1 := Get(s);
      IF c1 # Eof THEN Put1(CHR(c1)) END
    | "C": w := Word(s); Put1s(w^)
    | "t": IF ReadLine(s, line, len) THEN Text(line, len) END
    | "D": IF ~ReadLine(s, line, len) THEN len := 0 END; Draw(line, len)
    | "s":
      IF ScanInt(s) = -23 THEN ScanReal(s) END
    | "f": w := Word(s)
    | "H", "h":
      (* the first byte after the blanks is taken as a digit *)
      REPEAT c1 := Get(s) UNTIL c1 # ORD(" ");
      k := c1 - ORD("0");
      c1 := Get(s);
      WHILE IsDigit(c1) DO k := 10 * k + c1 - ORD("0"); c1 := Get(s) END;
      Unget(s, c1);
      IF ch = "H" THEN hpos := k ELSE hpos := hpos + k END
    | "w": IF output THEN RoffOut.Char(" ") END
    | "V": vpos := ScanInt(s)
    | "v": vpos := vpos + ScanInt(s)
    | "p": Page(ScanInt(s))
    | "n": SkipLine(s); Newline
    | "#": SkipLine(s)
    | "x": DevCntrl(s)
    ELSE
      RoffDiag.Begin; RoffDiag.String("unknown input character ");
      RoffDiag.Octal(c, 0); RoffDiag.Char(" "); RoffDiag.Char(ch);
      Fatal
    END
  END
END Conv;

PROCEDURE Usage(opt: CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String("invalid option -- '");
  RoffDiag.Char(opt); RoffDiag.String("'"); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Begin; RoffDiag.String("usage: "); RoffDiag.String(RoffDiag.name^);
  RoffDiag.String(" [-aN] [-dN] [-e] [-oLIST] [-w] [file ...]");
  RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(2)
END Usage;

PROCEDURE Stdin(): Source;
BEGIN
  IF stdinReader = NIL THEN stdinReader := RoffInput.OpenStdin("-") END;
  RETURN NewSource(stdinReader, TRUE)
END Stdin;

VAR
  i: INTEGER; arg: S.String; r: RoffInput.Reader; err: UnixErrors.Error;

BEGIN
  arg := RoffArgs.Get(0); arg := S.Basename(arg^);
  RoffDiag.SetName(arg^);
  output := FALSE; NEW(olist, 16); nolist := 0; dbg := 0; nowait := FALSE;
  hpos := 0; vpos := 0; horig := 0; vorig := 0; depth := 0;
  np := 0; npmax := 0; NEW(pgnum, 64); NEW(pgadr, 64);
  stdinReader := NIL; tty := -1;
  i := 1;
  LOOP
    IF i >= RoffArgs.count THEN EXIT END;
    arg := RoffArgs.Get(i);
    IF (arg[0] # "-") OR (arg[1] = 0X) THEN EXIT END;  (* #8b *)
    CASE arg[1] OF
    | "a", "e":  (* the aspect ratio, and not erasing: no terminal uses them *)
    | "o": Outlist(arg^, 2)
    | "d": dbg := S.Atoi(arg^, 2); IF dbg = 0 THEN dbg := 1 END
    | "w": nowait := TRUE
    ELSE Usage(arg[1])
    END;
    INC(i)
  END;
  wait := ~nowait & UnixTerminals.IsTerminal(1);
  IF i >= RoffArgs.count THEN
    Conv(Stdin())
  ELSE
    WHILE i < RoffArgs.count DO
      arg := RoffArgs.Get(i);
      IF arg^ = "-" THEN
        Conv(Stdin())
      ELSIF ~RoffInput.Open(arg^, r, err) THEN
        RoffDiag.Begin; RoffDiag.String("can't open "); RoffDiag.String(err.text);
        Fatal
      ELSE
        (* a directory reads as nothing, as Linux's read gives it *)
        IF ~RoffInput.IsDirectory(r) THEN Conv(NewSource(r, FALSE)) END;
        RoffInput.Close(r)
      END;
      INC(i)
    END
  END;
  Done
END ta.
