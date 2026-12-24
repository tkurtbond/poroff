MODULE TroffOut;
(*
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
 *)
(*
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n2.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n2.c	1.47 (gritter) 5/25/08
 *)
(*
 * University Copyright- Copyright (c) 1982, 1986, 1988
 * The Regents of the University of California
 * All Rights Reserved
 *
 * University Acknowledgment- Portions of this document are derived from
 * software developed by the University of California, Berkeley, and its
 * contributors.
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffOut: the output both troff and nroff make, its device's part
   apart (TroffDitOut for troff's ditroff, TroffTerminal for nroff's
   terminal). From n2.c: pchar, pchar1, outtp, outmb, outascii, oput,
   flusho, caseoutput and casepi; n5.c: casepo; n9.c: caselc_ctype;
   n4.c: the .lc_ctype register. CDDL, as they are.

   The output is kept in obuf, as the C keeps it, and written to
   standard output when it is full and at flusho: .ab drops what is
   not yet written, and a message is written after what came before
   it.

   .pi's filter is a pounix Process, its standard input the output's
   descriptor (RoffOut.SetOutput). The C forks and leaves the child to
   run on after troff ends; poroff waits for it at exit (ClosePipe,
   through RoffDiag.closeOutput), so its output is all there when troff
   returns. A name with no "/" is run from the current directory, as the
   C's execl does, not looked for in PATH. If the program can't be run,
   the C's child says so and troff's output goes to a pipe no one reads;
   here troff says so, and the output is thrown away.

   The diversions: d is the page, and dip what the output goes to, the
   page or the diversion being made (TroffPage's .di). A diversion's
   text goes to its macro through its Def, where the C writes it at
   offset, the place it shares with everything that writes a text.

   \X's text, and all of it under -a, goes out through outascii, as
   the C's does. \P's macros (olt) are kept here, where newline needs
   them. What the C does under #ifndef NROFF, the device's own, is
   done through the hooks ptlocale and poMoved, which TroffDitOut
   sets. html is never set. *)

IMPORT RoffOut, RoffArgs, S := RoffStrings,
  C := TroffChars, Dev := TroffDev, I := TroffInput, Ma := TroffMacros, N := TroffNum,
  E := TroffEnv, Es := TroffEscapes, F := TroffFonts, W := TroffWidth,
  T := TroffMain, St := TroffStreams,
  Cp := TroffCopy, CT := TroffCharTab, R := TroffRegs, TroffMsg, RoffDiag,
  UnixProcesses, UnixErrors, FT := TroffFontTab;

CONST
  ObufSz = 4096;  (* OBUFSZ *)
  Nl = 10;
  NTrap* = 20;  (* NTRAP: the traps of a page or a diversion *)

TYPE
  Tchar = C.Tchar;
  Ints* = POINTER TO ARRAY OF INTEGER;

  EnvPtr* = POINTER TO E.Env;

  (* a diversion, or the page: struct d *)
  Div* = POINTER TO DivDesc;
  DivDesc* = RECORD
    def*: Ma.Def;  (* the text it goes to: op *)
    curd*: INTEGER;  (* its name: \n(.z *)
    flss*: INTEGER;  (* the FLSS's not yet followed by their space *)
    boxenv*: EnvPtr;  (* .box's: the environment to go back to *)
    prev*: Div;  (* the one it is made in: d[dilev-1] *)
    alss*, blss*: INTEGER;  (* the space after and before the line
      being output (\x) *)
    nls*: INTEGER;  (* the space since the last line of text: .ns *)
    hnl*: INTEGER;  (* the highest place reached: \n(.h *)
    maxl*: INTEGER;  (* the widest line: \n(dl *)
    dnl*: INTEGER;  (* the diversion's depth: \n(dn *)
    mkline*: INTEGER;  (* where .mk marked, for .rt *)
    dimac*, ditrap*: INTEGER;  (* .dt's trap: its macro and place *)
    ditf*: BOOLEAN;  (* and it was sprung *)
    mlist*: ARRAY NTrap OF INTEGER;  (* the traps' macros, 0 for none *)
    nlist*: ARRAY NTrap OF INTEGER  (* and where they are, from the
      page's foot if negative *)
  END;

VAR
  obuf: ARRAY ObufSz OF CHAR;
  obufp: INTEGER;
  noOut*: BOOLEAN;  (* -z: no output: no_out *)
  ascii*: BOOLEAN;  (* -a *)
  tflg*: BOOLEAN;  (* a transparent line is being output *)
  print*: INTEGER;  (* not 0 if this page is to be printed (-o): a count, as
    in the C, which .P shows *)
  d*, dip*: Div;  (* the page, and where the output goes *)
  ralss*: INTEGER;  (* the last \x after the line: \n(.a *)
  po*, po1: INTEGER;  (* the page offset: .po's, and the one before *)
  realpage*: INTEGER;  (* the pages begun *)
  ctype: S.String;  (* the locale troff is in, as setlocale(LC_CTYPE,
    NULL) gives it: \n[.lc_ctype] *)
  toolate: BOOLEAN;  (* something is written: .pi is too late *)
  (* the device's first write, before obuf's first is written: nroff's
     set_tty and twinit, which .pi stops, as it sets toolate *)
  firstWrite*: PROCEDURE;
  (* ptlocale, .lc_ctype's locale given to the device (troff's alone,
     under #ifndef NROFF in the C), or NIL *)
  ptlocale*: PROCEDURE (cp: S.String);
  (* .po's change of the page offset, by dx, made in the output
     (troff's alone, as ptlocale), or NIL *)
  poMoved*: PROCEDURE (dx: INTEGER);
  piped: UnixProcesses.Process;  (* .pi's program, or NIL *)
  olt*: Ints;  (* \P's macros, for newline *)
  nolt*: INTEGER;
  oltNext: BOOLEAN;  (* an OLT was output: the next tchar is its RQ *)
  (* pchar's: an HX was seen, the next motion its \x; in \X; in \D *)
  hx, xon, drawfcn: BOOLEAN;
  (* nroff -Tansi (PLAN.md, Phase 17.4): a \X's text, which the
     terminal turns into a tchar (a color's) or 0, and its text so far,
     its length (past xtext's end it is not kept) *)
  xcopy*: PROCEDURE (text-: ARRAY OF CHAR): Tchar;
  xtext: ARRAY 500 OF CHAR;
  xlen: INTEGER;

(* Writing *)

(* oput: c into obuf, written out when full *)
PROCEDURE ^ Flusho*;

(* a diversion with nothing in it, nor traps *)
PROCEDURE NewDiv*(): Div;
VAR p: Div; k: INTEGER;
BEGIN
  NEW(p);
  p.alss := 0; p.blss := 0; p.nls := 0; p.hnl := 0; p.maxl := 0;
  p.dnl := 0; p.mkline := 0; p.dimac := 0; p.ditrap := 0; p.ditf := FALSE;
  p.curd := 0; p.flss := 0; p.boxenv := NIL; p.prev := NIL;
  FOR k := 0 TO NTrap - 1 DO p.mlist[k] := 0; p.nlist[k] := 0 END;
  RETURN p
END NewDiv;

PROCEDURE Put*(c: CHAR);
BEGIN
  obuf[obufp] := c; INC(obufp);
  IF obufp >= ObufSz THEN Flusho END
END Put;

(* fdprintf's %s; and its formats' literal text *)
PROCEDURE PutStr*(s-: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Put(s[i]); INC(i) END
END PutStr;


(* flusho: obuf written out, unless -z *)
PROCEDURE Flusho*;
BEGIN
  IF obufp = 0 THEN RETURN END;
  IF ~noOut THEN
    IF ~toolate THEN
      toolate := TRUE;
      IF firstWrite # NIL THEN firstWrite END
    END;
    RoffOut.Bytes(obuf, obufp); RoffOut.Flush
  END;
  obufp := 0
END Flusho;

(* .ab's: what is not yet written dropped *)
PROCEDURE DropOutput*;
BEGIN
  obufp := 0
END DropOutput;

(* outtp: a character of a transparent line. The C writes it through
   fdprintf's %c, which keeps its low 7 bits, and drops it if that
   leaves 0, since fdprintf copies its buffer as a C string. A
   character read in copy mode goes through %lc, meant to write it as
   a multibyte character, but the C tests the format's letter, not the
   character, and writes its low byte. An escape copy mode turned into
   an internal code goes out as that code (\% as 024, \& as 022), as
   the user chose to keep (PLAN.md, Phase 7.5, chunk 2, #1a). *)
PROCEDURE Outtp(i: Tchar);
VAR j: INTEGER;
BEGIN
  IF Dev.dev.terminal THEN RETURN END;  (* nroff writes none of it *)
  j := C.Cbits(i);
  IF C.IsCopy(i) THEN j := j MOD 100H ELSE j := j MOD 80H END;
  IF j # 0 THEN Put(CHR(j)) END
END Outtp;

(* outmb: i's character in UTF-8, through its font's Unicode code (or
   its own code, read in copy mode); failing that \(xx, the first two
   letters of its name *)
PROCEDURE Outmb(i: Tchar);
VAR j, f, wc, n, k: INTEGER; buf: ARRAY 8 OF CHAR;
BEGIN
  j := C.Cbits(i);
  IF j < 7FH THEN Put(CHR(j)); RETURN END;
  IF C.IsCopy(i) THEN wc := j
  ELSE
    f := C.Fbits(i);
    IF f = 0 THEN f := E.env.font END;
    wc := F.Tr2un(j, f)
  END;
  n := 0;
  IF (wc # -1) & Ma.PutUtf8(wc, buf, n) THEN
    FOR k := 0 TO n - 1 DO Put(buf[k]) END
  ELSIF j < 128 + FT.nchtab THEN
    Put("\"); Put("(");
    (* the empty name after the device's is chname's start, as Pnc's *)
    IF j - 128 < F.dev.nnames THEN k := j - 128 ELSE k := 0 END;
    IF F.dev.nnames > 0 THEN
      n := 0;
      WHILE (n < 2) & (n < LEN(F.dev.names[k]^)) & (F.dev.names[k][n] # 0X) DO
        Put(F.dev.names[k][n]); INC(n)
      END
    END
  END
END Outmb;

(* outascii: i "in best-guess ascii": \X's text, and -a's output *)
PROCEDURE Outascii*(i: Tchar);
VAR j, f, k: INTEGER; r: Ma.Codes; t: Tchar;
BEGIN
  j := C.Cbits(i);
  f := C.Fbits(i);
  IF j = C.Filler THEN RETURN END;
  IF C.IsAdjSpc(i) THEN RETURN END;
  IF C.IsMot(i) THEN Put(" "); RETURN END;
  IF (j < 7FH) & (j >= ORD(" ")) OR (j = Nl) THEN Put(CHR(j)); RETURN END;
  IF f = 0 THEN f := W.xfont END;
  r := NIL;
  IF C.IsLig(i) & (Ma.ligature # NIL) THEN r := Ma.ligature(f, j) END;
  IF j = C.DrawFcn THEN PutStr("\D")
  ELSIF (j = FT.cHyphen) OR (j = FT.cMinus) THEN Put("-")
  ELSIF j = C.XOn THEN PutStr("\X")
  ELSIF r # NIL THEN
    (* sfmask(i): a ligature has its size and font, or chbits's *)
    IF C.Sfbits(i) = 0 THEN t := E.env.chbits ELSE t := C.SetSfbits(0, C.Sfbits(i)) END;
    k := 0;
    WHILE r[k] # 0 DO Outmb(C.SetCbits(t, r[k])); INC(k) END
  ELSIF j = C.WordSp THEN (* "nothing at all" *)
  ELSIF j > 7FH THEN Outmb(i)
  END
END Outascii;


(* The locale's name, as setlocale(LC_CTYPE, NULL) gives it once set
   from the environment: LC_ALL, LC_CTYPE or LANG, the first not
   empty, else C. The C library's would be C too if the locale named
   is not installed; that is not looked at. *)
PROCEDURE Locale*(): S.String;
VAR s: S.String;
BEGIN
  s := RoffArgs.Getenv("LC_ALL");
  IF (s = NIL) OR (s[0] = 0X) THEN s := RoffArgs.Getenv("LC_CTYPE") END;
  IF (s = NIL) OR (s[0] = 0X) THEN s := RoffArgs.Getenv("LANG") END;
  IF (s = NIL) OR (s[0] = 0X) THEN s := S.New("C") END;
  RETURN s
END Locale;

(* caselc_ctype: .lc_ctype name, the locale, given to the
   postprocessor by x X LC_CTYPE; an empty name is the environment's.
   Input and output stay UTF-8 whatever it is (decision 3). *)
(* TRUE if the locale name names a codeset, after its "." and before
   any "@", that isn't UTF-8 (UTF-8 or utf8, in either case). A name
   with no codeset (en_US, C) names none, and isn't warned of: tmac/g's
   .lc_ctype en_US would warn on every run (Phase 15.2's #1b). *)
PROCEDURE OtherCodeset(name-: ARRAY OF CHAR): BOOLEAN;
VAR i, j: INTEGER; cs: ARRAY 8 OF CHAR; ch: CHAR;
BEGIN
  i := 0;
  WHILE (name[i] # 0X) & (name[i] # ".") DO INC(i) END;
  IF name[i] = 0X THEN RETURN FALSE END;
  INC(i); j := 0;
  WHILE (name[i] # 0X) & (name[i] # "@") & (j < LEN(cs) - 1) DO
    ch := name[i];
    IF (ch >= "a") & (ch <= "z") THEN ch := CHR(ORD(ch) - 32) END;
    IF ch # "-" THEN cs[j] := ch; INC(j) END;
    INC(i)
  END;
  cs[j] := 0X;
  RETURN ~(((name[i] = 0X) OR (name[i] = "@")) & (cs = "UTF8"))
END OtherCodeset;

(* caselc_ctype: .lc_ctype name. poroff reads its input as UTF-8 under
   every locale (decision 3), so the name is only a label: it is written
   in the output and given by \n[.lc_ctype], with a warning if it names
   a codeset other than UTF-8 (#2b, PLAN.md, Phase 8.4, chunk 2; Phase
   15.2's #1b). The C's setlocale
   also tells whether the locale is installed, leaving the register
   unchanged if not; poroff can't tell. *)
PROCEDURE CaseLcCtype;
VAR buf, n: S.String; c, i: INTEGER; b: BOOLEAN;
BEGIN
  b := I.Skip(TRUE);
  NEW(buf, 16); i := 0;
  LOOP
    c := I.Getach() MOD 100H;
    IF (c = 0) OR (c = ORD(" ")) OR (c = 0AH) THEN EXIT END;
    IF i + 1 >= LEN(buf^) THEN
      NEW(n, 2 * LEN(buf^)); COPY(buf^, n^); buf := n
    END;
    buf[i] := CHR(c); INC(i); buf[i] := 0X
  END;
  buf[i] := 0X;
  IF buf[0] = 0X THEN ctype := Locale() ELSE ctype := buf END;
  IF (buf[0] # 0X) & OtherCodeset(buf^) THEN
    TroffMsg.Begin; RoffDiag.String("lc_ctype: "); RoffDiag.String(buf^);
    RoffDiag.String(" is not a UTF-8 locale; input is still read as UTF-8");
    TroffMsg.End
  END;
  IF ptlocale # NIL THEN ptlocale(buf) END
END CaseLcCtype;

PROCEDURE RegLcCtype(VAR v: R.Value);
VAR k: INTEGER;
BEGIN
  v.kind := R.Text; k := 0;
  WHILE ctype[k] # 0X DO R.Put(v.text, ORD(ctype[k])); INC(k) END
END RegLcCtype;

(* casepi: .pi program, the output piped to program, run with no
   arguments, if nothing has been written yet. As execl, the C looks
   for it where it is named, not on PATH: a bare name is given here
   as ./name, which is its argv[0] too. The C's child, if program
   can't be run, says so and exits, and troff's output goes into a
   pipe no one reads; here it is thrown away. *)
PROCEDURE CasePi;
VAR cmd: UnixProcesses.Command; err: UnixErrors.Error; name: S.String;
  k: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  IF toolate OR (I.Getname() = 0X) THEN
    TroffMsg.Error("Pipe not created."); RETURN
  END;
  k := 0;
  WHILE (I.nextf[k] # 0X) & (I.nextf[k] # "/") DO INC(k) END;
  IF I.nextf[k] = "/" THEN name := S.New(I.nextf^)
  ELSE name := S.Concat("./", I.nextf^)
  END;
  cmd := UnixProcesses.NewCommand(name^);
  UnixProcesses.SetInput(cmd, UnixProcesses.pipe);
  toolate := TRUE;
  IF UnixProcesses.Start(cmd, piped, err) THEN RoffOut.SetOutput(piped.in)
  ELSE
    TroffMsg.Begin; RoffDiag.String("Cannot exec "); RoffDiag.String(I.nextf^);
    TroffMsg.End;
    RoffOut.SetOutput(-1)
  END
END CasePi;

(* At the end, .pi's pipe is closed and its program waited for, so
   that all it writes is written before troff exits (#1b) *)
PROCEDURE ClosePipe*;
VAR err: UnixErrors.Error; b: BOOLEAN;
BEGIN
  IF piped = NIL THEN RETURN END;
  RoffOut.SetOutput(-1);
  UnixProcesses.CloseInput(piped);
  b := UnixProcesses.Wait(piped, err);
  UnixProcesses.Close(piped);
  piped := NIL
END ClosePipe;


PROCEDURE ^ Pchar*(i: Tchar);

(* The text of the .char character (or \Z) charout[n], up to its 0,
   newline or FLSS, through pchar; as fmtchar, so .bd and .cs leave it
   alone *)
PROCEDURE PcharText*(n: INTEGER);
VAR b: Ma.Body; p, c: INTEGER; i: Tchar;
BEGIN
  INC(Cp.fmtchar);
  b := CT.charout[n].op; p := 0;
  IF b # NIL THEN
    LOOP
      IF p >= LEN(b.c^) THEN EXIT END;
      i := b.c[p]; c := C.Cbits(i);
      IF (i = 0) OR (c = Nl) OR (c = C.Flss) THEN EXIT END;
      Pchar(i); INC(p)
    END
  END;
  DEC(Cp.fmtchar)
END PcharText;


PROCEDURE GrowOlt;
VAR o: Ints; k: INTEGER;
BEGIN
  IF olt = NIL THEN NEW(olt, 4)
  ELSE
    NEW(o, 2 * LEN(olt^));
    FOR k := 0 TO nolt - 1 DO o[k] := olt[k] END;
    olt := o
  END
END GrowOlt;

(* pchar1: i output, or into the diversion *)
PROCEDURE Pchar1*(i: Tchar);
VAR c: INTEGER;
BEGIN
  IF dip # d THEN
    (* An FLSS's space, the next tchar, is a number, not a character,
       and is not marked *)
    c := C.Cbits(i);
    IF i = C.Flss THEN INC(dip.flss)
    ELSIF dip.flss > 0 THEN DEC(dip.flss)
    ELSIF ~C.IsMot(i) & ((c > 32) OR (c = C.XFunc)) & ~tflg THEN
      i := C.With(i, C.DiBit)
    END;
    Ma.Put(dip.def, i);
    RETURN
  END;
  IF ~tflg & (print = 0) THEN
    IF C.Cbits(i) = Nl THEN dip.alss := 0; dip.blss := 0 END;
    RETURN
  END;
  IF noOut THEN RETURN END;
  IF tflg THEN Outtp(i); RETURN END;
  IF C.IsXFunc(i, C.Olt) THEN
    (* \P's: its macro's name, an RQ, is the next tchar *)
    IF (olt = NIL) OR (nolt = LEN(olt^)) THEN GrowOlt END;
    oltNext := TRUE;
    RETURN
  END;
  IF (ascii OR Dev.dev.terminal) & C.IsXFunc(i, C.Char) THEN
    (* -a, or a terminal: a .char character's text, in place of it *)
    IF CT.Index(i) >= 0 THEN PcharText(C.Sbits(i)) END;
    RETURN
  END;
  IF oltNext THEN olt[nolt] := Es.FetchRq(i); INC(nolt); oltNext := FALSE END;
  IF ascii THEN Outascii(i) ELSE Dev.dev.Ptout(i) END
END Pchar1;

(* pchar: i output, its code through .tr (or .trnt, if transparent) and
   its font's .ftr; HX's motion is the line's \x *)
PROCEDURE Pchar*(i: Tchar);
VAR j: INTEGER; tab: F.Ints;
BEGIN
  IF hx THEN
    hx := FALSE;
    j := C.AbsMot(i);
    IF C.IsNMot(i) THEN
      IF j > dip.blss THEN dip.blss := j END
    ELSE
      IF j > dip.alss THEN dip.alss := j END;
      ralss := dip.alss
    END;
    RETURN
  END;
  IF C.IsMot(i) THEN Pchar1(i); RETURN END;
  j := C.Cbits(i);
  IF (j = 0) OR (j = C.Imp) OR (j = C.Right) OR (j = C.Left)
      OR (j = C.HX) THEN
    IF j = C.HX THEN hx := TRUE END;
    IF I.xflag = 0 THEN RETURN END;
    i := C.Filler; j := C.Filler  (* "avoid kerning in output routine" *)
  ELSIF j = C.XOn THEN xon := TRUE
  ELSIF j = C.XOff THEN xon := FALSE
  ELSIF j = C.DrawFcn THEN drawfcn := ~drawfcn
  ELSIF (j = C.Presc) & (dip = d) THEN j := Ma.eschar
  END;
  IF (I.xflag = 0) OR ~C.IsDi(i) THEN
    IF tflg THEN tab := FT.trnttab ELSE tab := FT.trtab END;
    IF j < LEN(tab^) THEN j := tab[j] END;
    i := C.SetCbits(i, j);
    (* a terminal has no .ftr *)
    IF ~xon & ~drawfcn & ~Dev.dev.terminal THEN
      i := C.SetCbits(i, F.Ftrans(C.Fbits(i), C.Cbits(i)))
    END
  END;
  (* nroff has no \X: what is between XON and XOFF is dropped. Under
     -Tansi it is gathered, and given at XOFF to xcopy, whose tchar
     follows the XOFF, into the line or the diversion *)
  IF Dev.dev.terminal & (I.xflag # 0) THEN
    IF xcopy # NIL THEN
      IF j = C.XOn THEN xlen := 0
      ELSIF xon THEN
        IF j = C.Unpad THEN j := ORD(" ") END;
        IF (xlen < LEN(xtext) - 1) & (j > 0) & (j < 128) THEN
          xtext[xlen] := CHR(j); INC(xlen)
        END
      ELSIF j = C.XOff THEN
        Pchar1(i);
        xtext[xlen] := 0X; xlen := 0;
        i := xcopy(xtext);
        IF i = 0 THEN RETURN END
      END
    END;
    IF xon THEN RETURN END
  END;
  Pchar1(i)
END Pchar;

(* A character of a \! line *)
PROCEDURE Transparent(i: Tchar);
BEGIN
  tflg := TRUE; Pchar(i); tflg := FALSE
END Transparent;


PROCEDURE RealPage*(): INTEGER;
BEGIN
  RETURN realpage
END RealPage;

(* A character of .output's text: one outside ASCII in UTF-8, as the C
   means its %lc to write it, where Outtp, for \!, keeps the C's low
   byte (Phase 17.15): a PDF's bookmarks and title go this way *)
PROCEDURE OutputChar(i: Tchar);
VAR j, k, n: INTEGER; buf: ARRAY 8 OF CHAR;
BEGIN
  j := C.Cbits(i); n := 0;
  IF ~Dev.dev.terminal & C.IsCopy(i) & (j >= 80H) & Ma.PutUtf8(j, buf, n)
  THEN
    FOR k := 0 TO n - 1 DO Put(buf[k]) END
  ELSE Outtp(i)
  END
END OutputChar;

(* caseoutput: .output's text, read in copy mode, put straight into
   the output, a leading " dropped, up to its newline, which goes too *)
PROCEDURE CaseOutput;
VAR i: Tchar;
BEGIN
  INC(I.copyf);
  IF ~I.Skip(FALSE) THEN
    i := I.Getch();
    IF C.Cbits(i) = ORD('"') THEN i := I.Getch() END;
    WHILE (i # 0) & ~I.abandoned DO
      OutputChar(i);
      IF C.Cbits(i) = 0AH THEN i := 0 ELSE i := I.Getch() END
    END
  END;
  DEC(I.copyf)
END CaseOutput;

(* casepo: .po, the page offset; the next line moves to it *)
PROCEDURE CasePo;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN i := po1
  ELSE
    i := N.Hnumb(po);
    IF i < 0 THEN i := 0 END
  END;
  po1 := po;
  po := i;
  IF poMoved # NIL THEN poMoved(po - po1) END
END CasePo;

(* The requests and hooks of this layer; after TroffWidth's Init, and
   before the device's output (TroffDitOut's or TroffTerminal's) *)
PROCEDURE Init*;
BEGIN
  I.realpage := RealPage;
  St.flusho := Flusho; St.dropOutput := DropOutput;
  T.transparent := Transparent; T.Set("output", CaseOutput);
  T.Set("po", CasePo);
  T.Set("lc_ctype", CaseLcCtype); T.Set("pi", CasePi);
  R.Enter(".lc_ctype", RegLcCtype);
  RoffDiag.closeOutput := ClosePipe;
  ctype := Locale()
END Init;

BEGIN
  obufp := 0; noOut := FALSE; toolate := FALSE; firstWrite := NIL;
  ptlocale := NIL; poMoved := NIL; piped := NIL; ascii := FALSE;
  tflg := FALSE; print := 1;
  d := NewDiv();
  dip := d; ralss := 0; po := 0; po1 := 0; realpage := 0;
  olt := NIL; nolt := 0; oltNext := FALSE;
  hx := FALSE; xon := FALSE; drawfcn := FALSE;
  xcopy := NIL; xlen := 0
END TroffOut.
