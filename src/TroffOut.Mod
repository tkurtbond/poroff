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
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "t10.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t10.c	1.98 (gritter) 8/19/08
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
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

(* TroffOut: troff's output, ditroff. From n2.c: pchar, pchar1,
   outtp, outmb, outascii, oput, flusho, caseoutput, casepi and
   n1.c's casecf's copying (CopyFile); n5.c: casepo; n9.c:
   caselc_ctype; n4.c: the .lc_ctype register; t10.c: ptinit's header, ptout, ptout0, pnc, okern, pthorscale,
   pttrack, ptps, ptfont, ptfpcmd, ptlead, ptesc, ptsupplyfont,
   ptlocale, ptanchor, _ptlink, ptyon, ptpapersize, ptcut, newpage,
   pttrailer, ptstop and dostop. CDDL, as they are.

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
   the C's does. The anchors and links,
   the paper's boxes and \P's macros (olt) are kept here, where the
   output needs them; TroffDevice makes them.

   Not here yet, each with the phase that brings it: .char's
   characters (CHAR, 8.4).
   html is never set. *)

IMPORT RoffOut, RoffReals, RoffAfm, RoffArgs, S := RoffStrings,
  C := TroffChars, Dev := TroffDev, I := TroffInput, Ma := TroffMacros, N := TroffNum,
  E := TroffEnv, Es := TroffEscapes, F := TroffFonts, W := TroffWidth,
  T := TroffMain, St := TroffStreams,
  Cp := TroffCopy, CT := TroffCharTab, R := TroffRegs, TroffMsg, RoffDiag,
  UnixProcesses, UnixErrors, UnixFiles, FT := TroffFontTab;

CONST
  ObufSz = 4096;  (* OBUFSZ *)
  LnSize = 680;  (* LNSIZE: oline's first size *)
  LaFact = 10000;  (* LAFACT: letter shapes in 1/LAFACT *)
  Nl = 10;
  NTrap* = 20;  (* NTRAP: the traps of a page or a diversion *)
  Given* = 0;  Media* = 1;  (* a Box's flag *)

TYPE
  Tchar = C.Tchar;
  Tchars = POINTER TO ARRAY OF Tchar;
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

  (* \A's anchor, or \T's or \W's link: struct ref *)
  Ref* = POINTER TO RefDesc;
  RefDesc* = RECORD
    cnt*: INTEGER;  (* its number, in the XFUNC's size bits *)
    name*: S.String;
    next*: Ref
  END;

  (* .papersize's (val[2], val[3]), or .trimat's and its kin's: struct
     box. Set if Given is in flag; .mediasize's has Media too. *)
  Box* = RECORD
    val*: ARRAY 4 OF INTEGER;
    flag*: SET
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
  hpos, vpos: INTEGER;  (* where the output is on the page *)
  esc, lead: INTEGER;  (* the motions not yet output *)
  realpage: INTEGER;  (* the pages begun *)
  oline: Tchars;  (* the line being output *)
  olinep: INTEGER;
  mtrack: INTEGER;  (* the track the output has *)
  mhorscale: LONGREAL;  (* the horizontal scale it has *)
  mzoom: REAL;  (* the zoom it has *)
  locale: S.String;  (* ptlocale's lp *)
  ctype: S.String;  (* the locale troff is in, as setlocale(LC_CTYPE,
    NULL) gives it: \n[.lc_ctype] *)
  toolate: BOOLEAN;  (* something is written: .pi is too late *)
  piped: UnixProcesses.Process;  (* .pi's program, or NIL *)
  anchors*, links*, ulinks*: Ref;  (* \A's, \T's and \W's, the last
    made first *)
  mediasize*, trimat*, bleedat*, cropat*: Box;
  linkout: INTEGER;  (* the link being output: its number *)
  linkU: BOOLEAN;  (* it is a \W link, a ULink *)
  linkhp: INTEGER;  (* where it began, or where the line did *)
  olt*: Ints;  (* \P's macros, for newline *)
  nolt*: INTEGER;
  oltNext: BOOLEAN;  (* an OLT was output: the next tchar is its RQ *)
  (* pchar's: an HX was seen, the next motion its \x; in \X; in \D *)
  hx, xon, drawfcn: BOOLEAN;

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

PROCEDURE Put(c: CHAR);
BEGIN
  obuf[obufp] := c; INC(obufp);
  IF obufp >= ObufSz THEN Flusho END
END Put;

(* fdprintf's %s; and its formats' literal text *)
PROCEDURE PutStr(s-: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Put(s[i]); INC(i) END
END PutStr;

(* %d *)
PROCEDURE PutInt(n: INTEGER);
VAR dg: ARRAY 12 OF CHAR; i: INTEGER; m: LONGINT;
BEGIN
  m := n;
  IF m < 0 THEN Put("-"); m := -m END;
  i := 0;
  REPEAT dg[i] := CHR(ORD("0") + SHORT(m MOD 10)); INC(i); m := m DIV 10
  UNTIL m = 0;
  WHILE i > 0 DO DEC(i); Put(dg[i]) END
END PutInt;

(* %g *)
PROCEDURE PutG(x: LONGREAL);
VAR s: ARRAY 40 OF CHAR;
BEGIN
  RoffReals.G(x, s); PutStr(s)
END PutG;

(* flusho: obuf written out, unless -z *)
PROCEDURE Flusho*;
BEGIN
  IF obufp = 0 THEN RETURN END;
  IF ~noOut THEN
    toolate := TRUE; RoffOut.Bytes(obuf, obufp); RoffOut.Flush
  END;
  obufp := 0
END Flusho;

(* .ab's: what is not yet written dropped *)
PROCEDURE DropOutput;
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
PROCEDURE Outascii(i: Tchar);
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

(* The parts of the output *)

(* ptesc: the horizontal motion esc, made *)
PROCEDURE Ptesc;
BEGIN
  INC(hpos, esc);
  IF esc > 0 THEN
    Put("h");
    IF (esc >= 10) & (esc < 100) THEN
      Put(CHR(ORD("0") + esc DIV 10)); Put(CHR(ORD("0") + esc MOD 10))
    ELSE PutInt(esc)
    END
  ELSE PutStr("H"); PutInt(hpos); Put(0AX)
  END;
  esc := 0
END Ptesc;

(* ptlead: the vertical motion lead, made *)
PROCEDURE Ptlead*;
BEGIN
  INC(vpos, lead);
  IF ~ascii THEN Put("V"); PutInt(vpos); Put(0AX) END;
  lead := 0
END Ptlead;

(* pthorscale: the horizontal scale, if it changed, or always *)
PROCEDURE Pthorscale(always: BOOLEAN);
BEGIN
  IF (W.horscale # 0) OR (mhorscale # 0) THEN
    IF always OR (mhorscale # W.horscale) THEN
      PutStr("x X HorScale ");
      IF W.horscale # 0 THEN PutG(W.horscale) ELSE PutG(1.0) END;
      Put(0AX)
    END;
    mhorscale := W.horscale
  ELSE mhorscale := 0
  END
END Pthorscale;

(* pttrack: the track, if it changed, or always *)
PROCEDURE Pttrack(always: BOOLEAN);
VAR t: INTEGER;
BEGIN
  t := W.lasttrack + W.lettrack;
  IF (I.xflag # 0) & ((W.lasttrack # 0) OR (W.lettrack # 0) OR (mtrack # 0))
  THEN
    IF always OR (mtrack # t) THEN
      PutStr("x X Track "); PutInt(t); Put(0AX)
    END;
    mtrack := t
  ELSE mtrack := 0
  END
END Pttrack;

(* ptps: the size xpts, the nearest of the device's not smaller, or
   its largest; any size, under -x, if the device has them *)
PROCEDURE Ptps*;
VAR i, j, k: INTEGER; s: LONGREAL; z: REAL; found, any: BOOLEAN;
BEGIN
  i := W.xpts;
  j := 0;
  LOOP
    k := F.pstab[j];
    IF i <= k THEN EXIT END;
    IF k = 0 THEN DEC(j); k := F.pstab[j]; EXIT END;
    INC(j)
  END;
  found := k = i;
  any := F.dev.anysize & (I.xflag # 0);
  IF any THEN k := i END;
  s := W.U2pts(k);
  z := F.pos[W.xfont].zoom;
  IF (z # 0) & any THEN s := s * z END;
  IF any & (~found OR (z # 0) & (z # 1)) THEN
    PutStr("s-23 "); PutG(s); Put(0AX)
  ELSE Put("s"); PutInt(SHORT(ENTIER(s))); Put(0AX)
  END;
  W.mpts := W.xpts; mzoom := z;
  Pttrack(FALSE); Pthorscale(FALSE)
END Ptps;

(* ptfont: the font xfont *)
PROCEDURE Ptfont;
BEGIN
  W.mfont := W.xfont;
  Put("f"); PutInt(W.xfont); Put(0AX);
  mtrack := 0;
  Pttrack(TRUE); Pthorscale(TRUE)
END Ptfont;

(* ptfpcmd: the font name, at f, from path with the spec flags *)
PROCEDURE Ptfpcmd(f: INTEGER; name, path: S.String; flags: INTEGER);
BEGIN
  IF ascii THEN RETURN END;
  PutStr("x font "); PutInt(f); Put(" "); PutStr(name^);
  IF path # NIL THEN
    Put(" "); PutStr(path^);
    IF flags # 0 THEN Put(" "); PutInt(flags) END
  END;
  Put(0AX);
  Ptfont  (* "make sure that it gets noticed" *)
END Ptfpcmd;

(* ptsupplyfont: the font file the postprocessor is to supply *)
PROCEDURE Ptsupplyfont(fontname, file: S.String);
BEGIN
  IF ascii THEN RETURN END;
  PutStr("x X SupplyFont "); PutStr(fontname^); Put(" ");
  PutStr(file^); Put(0AX)
END Ptsupplyfont;

(* ptlocale: the locale cp kept, if not NIL; written if a page has
   begun and the device asks for it *)
PROCEDURE Ptlocale(cp: S.String);
BEGIN
  IF cp # NIL THEN locale := cp END;
  IF ascii OR (realpage = 0) OR (locale = NIL) OR ~F.dev.lcCtype THEN
    RETURN
  END;
  PutStr("x X LC_CTYPE "); PutStr(locale^); Put(0AX)
END Ptlocale;

(* The locale's name, as setlocale(LC_CTYPE, NULL) gives it once set
   from the environment: LC_ALL, LC_CTYPE or LANG, the first not
   empty, else C. The C library's would be C too if the locale named
   is not installed; that is not looked at. *)
PROCEDURE Locale(): S.String;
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
(* TRUE if the locale name's codeset, after its "." and before any
   "@", is UTF-8 (UTF-8 or utf8, in either case) *)
PROCEDURE IsUtf8(name-: ARRAY OF CHAR): BOOLEAN;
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
  RETURN ((name[i] = 0X) OR (name[i] = "@")) & (cs = "UTF8")
END IsUtf8;

(* caselc_ctype: .lc_ctype name. poroff reads its input as UTF-8 under
   every locale (decision 3), so the name is only a label: it is written
   in the output and given by \n[.lc_ctype], with a warning if it isn't
   a UTF-8 locale (#2b, PLAN.md, Phase 8.4, chunk 2). The C's setlocale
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
  IF (buf[0] # 0X) & ~IsUtf8(buf^) THEN
    TroffMsg.Begin; RoffDiag.String("lc_ctype: "); RoffDiag.String(buf^);
    RoffDiag.String(" is not a UTF-8 locale; input is still read as UTF-8");
    TroffMsg.End
  END;
  Ptlocale(buf)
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
PROCEDURE ClosePipe;
VAR err: UnixErrors.Error; b: BOOLEAN;
BEGIN
  IF piped = NIL THEN RETURN END;
  RoffOut.SetOutput(-1);
  UnixProcesses.CloseInput(piped);
  b := UnixProcesses.Wait(piped, err);
  UnixProcesses.Close(piped);
  piped := NIL
END ClosePipe;

(* casecf's output: the file fd's bytes put straight into the output,
   once the line is broken (TroffFileReqs) and the output brought to
   the page offset, the size and the font. The C writes them past
   no_out, as here. *)
PROCEDURE CopyFile*(fd: LONGINT);
VAR buf: ARRAY 512 OF CHAR; n: LONGINT; err: UnixErrors.Error;
BEGIN
  hpos := po; esc := E.env.un;
  Ptesc; Ptlead; Ptps; Ptfont; Flusho;
  WHILE UnixFiles.Read(fd, buf, 0, LEN(buf), n, err) & (n > 0) DO
    RoffOut.Bytes(buf, n)
  END;
  RoffOut.Flush
END CopyFile;

(* ptpapersize: .papersize's or .mediasize's size *)
PROCEDURE PtPaperSize*;
BEGIN
  IF ascii OR (mediasize.flag = {}) THEN RETURN END;
  PutStr("x X PaperSize "); PutInt(mediasize.val[2]); Put(" ");
  PutInt(mediasize.val[3]); Put(" ");
  IF Media IN mediasize.flag THEN Put("1") ELSE Put("0") END;
  Put(0AX)
END PtPaperSize;

PROCEDURE Cut1(name: ARRAY OF CHAR; VAR b: Box);
VAR k: INTEGER;
BEGIN
  IF b.flag # {} THEN
    PutStr("x X "); PutStr(name);
    FOR k := 0 TO 3 DO Put(" "); PutInt(b.val[k]) END;
    Put(0AX)
  END
END Cut1;

(* ptcut: .trimat's, .bleedat's and .cropat's boxes *)
PROCEDURE PtCut*;
BEGIN
  IF ascii THEN RETURN END;
  Cut1("TrimAt", trimat); Cut1("BleedAt", bleedat); Cut1("CropAt", cropat)
END PtCut;

(* The ref numbered n in the list r, or NIL *)
PROCEDURE FindRef(r: Ref; n: INTEGER): Ref;
BEGIN
  WHILE (r # NIL) & (r.cnt # n) DO r := r.next END;
  RETURN r
END FindRef;

(* ptanchor: \A's anchor n, where the output is *)
PROCEDURE PtAnchor(n: INTEGER);
VAR r: Ref;
BEGIN
  IF ascii THEN RETURN END;
  r := FindRef(anchors, n);
  IF r # NIL THEN
    PutStr("x X Anchor "); PutInt(vpos + lead - E.env.lss); Put(",");
    PutInt(hpos + esc); Put(" "); PutStr(r.name^); Put(0AX)
  END
END PtAnchor;

(* _ptlink: the link n of the list r, a Link or a ULink: its box, from
   where it began to where the output is, a point under the base line to
   8/10 of the size above it *)
PROCEDURE PtLink(n: INTEGER; r: Ref; type: ARRAY OF CHAR);
BEGIN
  IF ascii THEN RETURN END;
  r := FindRef(r, n);
  IF r # NIL THEN
    PutStr("x X "); PutStr(type); Put(" ");
    PutInt(linkhp); Put(","); PutInt(vpos + F.inch DIV 72); Put(",");
    PutInt(hpos + esc); Put(","); PutInt(vpos - E.env.pts * 8 DIV 10);
    Put(" "); PutStr(r.name^); Put(0AX)
  END
END PtLink;

(* pnc: the character k, not ASCII, by its name: a device's, a
   PostScript name of the AFM font a, or its number on its font *)
PROCEDURE Pnc(k: INTEGER; a: RoffAfm.Font);
VAR j: INTEGER;
BEGIN
  IF k >= FT.nchtab + 128 THEN
    j := k - FT.nchtab - 128 - 32;
    IF (a # NIL) & (j >= 0) & (j < LEN(a.fitab^)) THEN j := a.fitab[j]
    ELSE j := -1
    END;
    IF (j >= 0) & (j < a.nchars) & (a.names # NIL) & (a.names[j] # NIL) THEN
      PutStr("CPS"); PutStr(a.names[j]^); Put(0AX)
    ELSE Put("N"); PutInt(k - (FT.nchtab + 128)); Put(0AX)
    END
  ELSE
    Put("C");
    (* the empty name after the device's points, in the C's chtab, at
       chname's start: the device's first name (\N'-1') *)
    IF k - 128 < F.dev.nnames THEN PutStr(F.dev.names[k - 128]^)
    ELSIF F.dev.nnames > 0 THEN PutStr(F.dev.names[0]^)
    END;
    Put(0AX)
  END
END Pnc;

(* okern: the kerning of oline[p] and the character after it, past
   any letter spacing and shapes *)
PROCEDURE Okern(p: INTEGER): INTEGER;
VAR j, f: INTEGER;
BEGIN
  j := p + 1;
  LOOP
    IF j >= olinep THEN RETURN 0 END;
    IF C.Cbits(oline[j]) # C.XFunc THEN EXIT END;
    f := C.Fbits(oline[j]);
    IF (f # C.LetSp) & (f # C.NLetSp) & (f # C.LetSh) & (f # C.NLetSh) THEN
      EXIT
    END;
    INC(j)
  END;
  RETURN W.GetKw(oline[p], oline[j])
END Okern;

(* ptout0's drawing function at oline[p], its type at p + 1, its
   character at p + 2 and its arguments, motions, from p + 3 to its
   closing DRAWFCN, written as a D command; the place after it. The C
   reads an argument past the closing DRAWFCN (the next character's
   bits, or what lies past the line); here it is 0 (decision 11), as is
   the closing DRAWFCN's own (the C's 15 and more) read as one. *)
PROCEDURE Draw(p: INTEGER): INTEGER;
VAR e, n, c, k, dx, dy, dx2, dy2: INTEGER;

  (* argument n, from 3, or 0 *)
  PROCEDURE Arg(n: INTEGER): INTEGER;
  VAR v: INTEGER;
  BEGIN
    IF p + n >= e THEN RETURN 0 END;
    v := C.AbsMot(oline[p + n]);
    IF C.IsNMot(oline[p + n]) THEN v := -v END;
    RETURN v
  END Arg;

BEGIN
  e := p + 3;
  WHILE (e < olinep) & (C.Cbits(oline[e]) # C.DrawFcn) DO INC(e) END;
  dx := Arg(3); dy := Arg(4);
  IF p + 1 < e THEN c := C.Cbits(oline[p + 1]) ELSE c := 0 END;
  IF (c = ORD(C.DrawCircle)) OR (c = ORD(C.DrawCircleFi)) THEN
    Put("D"); Put(CHR(c)); Put(" "); PutInt(dx); Put(0AX);  (* dx is the
      diameter *)
    INC(hpos, dx)
  ELSIF (c = ORD(C.DrawEllipse)) OR (c = ORD(C.DrawEllipseFi)) THEN
    Put("D"); Put(CHR(c)); Put(" "); PutInt(dx); Put(" "); PutInt(dy);
    Put(0AX);
    INC(hpos, dx)
  ELSIF c = ORD(C.DrawLine) THEN
    IF p + 2 < e THEN k := C.Cbits(oline[p + 2]) ELSE k := ORD(".") END;
    PutStr("Dl "); PutInt(dx); Put(" "); PutInt(dy); Put(" ");
    IF k < 128 THEN Put(CHR(k))
    ELSIF k - 128 < F.dev.nnames THEN PutStr(F.dev.names[k - 128]^)
    ELSIF F.dev.nnames > 0 THEN PutStr(F.dev.names[0]^)
    END;
    Put(0AX);
    INC(hpos, dx); INC(vpos, dy)
  ELSIF c = ORD(C.DrawArc) THEN
    dx2 := Arg(5); dy2 := Arg(6);
    PutStr("Da "); PutInt(dx); Put(" "); PutInt(dy); Put(" ");
    PutInt(dx2); Put(" "); PutInt(dy2); Put(0AX);
    INC(hpos, dx + dx2); INC(vpos, dy + dy2)
  ELSE
    (* a spline, or "something else; copy it like spline" *)
    Put("D"); Put(CHR(c MOD 100H)); Put(" "); PutInt(dx); Put(" "); PutInt(dy);
    INC(hpos, dx); INC(vpos, dy);
    IF e > p + 4 THEN
      n := 5;
      WHILE p + n < e DO
        dx := Arg(n); dy := Arg(n + 1);
        Put(" "); PutInt(dx); Put(" "); PutInt(dy);
        INC(hpos, dx); INC(vpos, dy);
        INC(n, 2)
      END
    END;
    Put(0AX)
  END;
  RETURN e + 1
END Draw;

(* ptyon: \Y's macro i, its text as \X's is, a newline in it as a
   newline and a "+", one at its end left out *)
PROCEDURE PtYon(i: INTEGER);
VAR m: Ma.Macro; r: Ma.Reader; c: Tchar; nl: INTEGER;
BEGIN
  m := Ma.FindMx(i);
  IF (m = NIL) OR (m.body = NIL) THEN Ma.NoSuch(i); RETURN END;
  IF W.xfont # W.mfont THEN Ptfont END;
  IF (W.xpts # W.mpts) OR (F.pos[W.xfont].zoom # mzoom) THEN Ptps END;
  IF lead # 0 THEN Ptlead END;
  IF esc # 0 THEN Ptesc END;
  PutStr("x X ");
  Ma.OpenText(r, m);
  nl := 0;
  c := Ma.Read(r);
  WHILE c # 0 DO
    IF C.Cbits(c) # Nl THEN
      WHILE nl > 0 DO Put(0AX); Put("+"); DEC(nl) END;
      Outascii(c)
    ELSE INC(nl)
    END;
    c := Ma.Read(r)
  END;
  WHILE nl > 1 DO Put(0AX); Put("+"); DEC(nl) END;
  Put(0AX)
END PtYon;

PROCEDURE ^ Pchar*(i: Tchar);
PROCEDURE ^ Ptout0(p: INTEGER): INTEGER;

(* The text of the .char character (or \Z) charout[n], up to its 0,
   newline or FLSS, through pchar; as fmtchar, so .bd and .cs leave it
   alone *)
PROCEDURE PcharText(n: INTEGER);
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

(* ptchar1: the .char character charout[n] output where the output is,
   as a line of its own; the output then past it, by the width it was
   set at (or .cs's), unless z *)
PROCEDURE Ptchar1(n: INTEGER; z: BOOLEAN);
VAR savoline: Tchars; savolinep, savhpos, savvpos, savlettrack, k: INTEGER;
BEGIN
  savoline := oline; savolinep := olinep;
  NEW(oline, LnSize); olinep := 0;
  savlettrack := W.lettrack; W.lettrack := 0;
  savhpos := hpos + esc; savvpos := vpos + lead;
  PcharText(n);
  INC(Cp.fmtchar);
  k := 0;
  WHILE k < olinep DO k := Ptout0(k) END;
  DEC(Cp.fmtchar);
  oline := savoline; olinep := savolinep;
  W.lettrack := savlettrack;
  esc := savhpos - hpos;
  IF ~z THEN
    IF W.cs # 0 THEN INC(esc, W.cs)
    ELSE INC(esc, CT.charout[n].width + W.lettrack)
    END
  END;
  lead := savvpos - vpos
END Ptchar1;

(* ptchar: the .char character charout[n] output, twice under .bd *)
PROCEDURE Ptchar(n: INTEGER; z: BOOLEAN);
VAR savbd: INTEGER;
BEGIN
  Ptchar1(n, z);
  IF W.bd # 0 THEN
    DEC(W.bd, N.hor);
    INC(esc, W.bd);
    IF esc # 0 THEN Ptesc END;
    savbd := W.bd; W.bd := 0;
    Ptchar1(n, z);
    W.bd := savbd;
    IF C.IsZbit(CT.charout[n].ch) THEN DEC(esc, W.bd) END
  END;
  W.lettrack := 0
END Ptchar;

(* ptout0: the character at oline[p], output; the next one's place *)
PROCEDURE Ptout0(p: INTEGER): INTEGER;
VAR i: Tchar; j, k, w, f: INTEGER; z: BOOLEAN; a: RoffAfm.Font;
  r: LONGREAL; tfont: INTEGER;
BEGIN
  i := oline[p];
  k := C.Cbits(i);
  IF k = C.Filler THEN RETURN p + 1 END;
  IF C.IsMot(i) THEN
    j := C.AbsMot(i);
    IF C.IsNMot(i) THEN j := -j END;
    IF C.IsVMot(i) THEN INC(lead, j) ELSE INC(esc, j) END;
    RETURN p + 1
  END;
  IF k = C.XOn THEN
    IF W.xfont # W.mfont THEN Ptfont END;
    IF (W.xpts # W.mpts) OR (F.pos[W.xfont].zoom # mzoom) THEN Ptps END;
    IF lead # 0 THEN Ptlead END;
    IF esc # 0 THEN Ptesc END;
    PutStr("x X ");
    (* "not guaranteed of finding a XOFF if a word overflow error
       occured, so also bound this loop by olinep" *)
    INC(p);
    WHILE (p < olinep) & (C.Cbits(oline[p]) # C.XOff) DO
      Outascii(oline[p]); INC(p)
    END;
    Put(0AX);
    IF (p < olinep) & (C.Cbits(oline[p]) = C.XOff) THEN INC(p) END;
    RETURN p
  END;
  IF k = C.CharHt THEN
    IF I.xflag # 0 THEN
      W.xfont := C.Fbits(i);
      IF W.xfont # W.mfont THEN Ptfont END
    END;
    IF (W.xpts # W.mpts) OR (F.pos[W.xfont].zoom # mzoom) THEN Ptps END;
    r := W.U2pts(C.Sbits(i));
    j := SHORT(ENTIER(r));
    IF (j # r) & (I.xflag # 0) & F.dev.anysize THEN
      PutStr("x H -23 "); PutG(r); Put(0AX)
    ELSE PutStr("x H "); PutInt(j); Put(0AX)
    END;
    RETURN p + 1
  END;
  IF k = C.Slant THEN
    IF I.xflag # 0 THEN
      W.xfont := C.Fbits(i);
      IF W.xfont # W.mfont THEN Ptfont END
    END;
    PutStr("x S "); PutInt(C.Sbits(i) - 180); Put(0AX);
    RETURN p + 1
  END;
  IF k = C.WordSp THEN Put("w"); RETURN p + 1 END;
  IF k = C.FontPos THEN
    Ptfpcmd(0, F.Name(SHORT(ASH(i, -22))), NIL, 0);
    RETURN p + 1
  END;
  IF k = C.XFunc THEN
    f := C.Fbits(i);
    IF f = C.LetSp THEN W.lettrack := C.Sbits(i)
    ELSIF f = C.NLetSp THEN W.lettrack := -C.Sbits(i)
    ELSIF f = C.LetSh THEN (* the C's horscale is a float: its double rounded *)
      W.horscale := SHORT(1 + C.Sbits(i) / (LaFact * 1.0D0))
    ELSIF f = C.NLetSh THEN
      W.horscale := SHORT(1 - C.Sbits(i) / (LaFact * 1.0D0))
    ELSIF f = C.Anchor THEN PtAnchor(C.Sbits(i))
    ELSIF (f = C.LinkOn) OR (f = C.ULinkOn) THEN
      linkout := C.Sbits(i); linkhp := hpos + esc; linkU := f = C.ULinkOn
    ELSIF f = C.LinkOff THEN PtLink(C.Sbits(i), links, "Link"); linkout := 0
    ELSIF f = C.ULinkOff THEN
      PtLink(C.Sbits(i), ulinks, "ULink"); linkout := 0
    ELSIF f = C.Indent THEN
      IF linkout # 0 THEN INC(linkhp, C.Sbits(i)) END
    ELSIF f = C.YOn THEN
      (* the macro's name, an RQ, is the next tchar *)
      IF p + 1 >= olinep THEN RETURN p + 1 END;
      PtYon(Es.FetchRq(oline[p + 1]));
      RETURN p + 2
    ELSIF (f = C.Char) & (CT.Index(i) >= 0) THEN
      Ptchar(C.Sbits(i), C.IsZbit(i));
      IF ~C.IsZbit(i) THEN INC(esc, Okern(p)) END
    END;
    RETURN p + 1
  END;
  IF C.Sfbits(i) = W.oldbits THEN W.xfont := W.pfont; W.xpts := W.ppts
  ELSE W.Xbits(i, 2)
  END;
  IF (k < 32) & (k # C.DrawFcn) THEN RETURN p + 1 END;
  w := 0;
  IF k >= 32 THEN
    IF ~W.CachedWidth(k, w) THEN
      tfont := W.xfont;
      w := W.Getcw(k - 32);
      IF tfont # W.xfont THEN k := F.Ftrans(W.xfont, k) END
    END
  END;
  IF W.xfont # W.mfont THEN Ptfont END;
  IF (W.xpts # W.mpts) OR (F.pos[W.xfont].zoom # mzoom) THEN Ptps END;
  IF lead # 0 THEN Ptlead END;
  IF (W.lettrack # 0) OR (W.lasttrack # 0) OR (mtrack # 0) THEN
    Pttrack(FALSE)
  END;
  IF (W.horscale # 0) OR (mhorscale # 0) THEN Pthorscale(FALSE) END;
  INC(w, Okern(p));
  a := F.pos[W.xfont].afm;
  j := 0; z := FALSE;
  IF k # C.DrawFcn THEN
    IF (W.cs # 0) & (Cp.fmtchar = 0) THEN
      IF W.bd # 0 THEN INC(w, (W.bd - 1) * N.hor) END;
      (* C's /, toward 0 *)
      IF W.cs >= w THEN j := (W.cs - w) DIV 2 ELSE j := -((w - W.cs) DIV 2) END;
      w := W.cs - j;
      IF W.bd # 0 THEN DEC(w, (W.bd - 1) * N.hor) END
    END;
    IF C.IsZbit(i) THEN
      IF (W.cs # 0) & (Cp.fmtchar = 0) THEN w := -j ELSE w := 0 END;
      z := TRUE
    END
  END;
  INC(esc, j);
  IF k = C.DrawFcn THEN
    IF esc # 0 THEN Ptesc END;
    RETURN Draw(p)
  ELSIF k < 128 THEN
    (* "try to go faster and compress output" *)
    IF (esc > 0) & (esc < 100) THEN
      Put(CHR(ORD("0") + esc DIV 10)); Put(CHR(ORD("0") + esc MOD 10));
      Put(CHR(k));
      INC(hpos, esc); esc := 0
    ELSE
      IF esc # 0 THEN Ptesc END;
      Put("c"); Put(CHR(k)); Put(0AX)
    END
  ELSE
    IF esc # 0 THEN Ptesc END;
    Pnc(k, a)
  END;
  IF (W.bd # 0) & (Cp.fmtchar = 0) THEN
    DEC(W.bd, N.hor);
    INC(esc, W.bd);
    IF esc # 0 THEN Ptesc END;
    IF k < 128 THEN Put("c"); Put(CHR(k)); Put(0AX) ELSE Pnc(k, a) END;
    IF z THEN DEC(esc, W.bd) END
  END;
  INC(esc, w);
  W.lettrack := 0;
  W.horscale := 0;
  RETURN p + 1
END Ptout0;

(* ptout: i into the line; at its newline, the line output *)
PROCEDURE Ptout*(i: Tchar);
VAR dv, k, t, a, b: INTEGER; o: Tchars;
BEGIN
  IF C.IsAdjSpc(i) THEN RETURN END;
  IF olinep >= LEN(oline^) - 1 THEN
    (* room for i, and for the motion added at the newline *)
    NEW(o, LEN(oline^) + 100);
    FOR k := 0 TO olinep - 1 DO o[k] := oline[k] END;
    oline := o
  END;
  IF C.Cbits(i) # Nl THEN oline[olinep] := i; INC(olinep); RETURN END;
  IF olinep = 0 THEN INC(lead, E.env.lss); RETURN END;
  hpos := po;  (* the C's "???" *)
  esc := 0;
  Ptesc;  (* "the problem is to get back to the left end of the line" *)
  dv := 0;
  FOR k := 0 TO olinep - 1 DO
    IF C.IsMot(oline[k]) & C.IsVMot(oline[k]) THEN
      t := C.AbsMot(oline[k]);
      IF C.IsNMot(oline[k]) THEN t := -t END;
      INC(dv, t)
    END
  END;
  IF dv # 0 THEN
    INC(N.vflag);
    oline[olinep] := Es.Makem(-dv); INC(olinep);
    N.vflag := 0
  END;
  b := dip.blss + E.env.lss;
  INC(lead, dip.blss + E.env.lss);
  dip.blss := 0;
  IF linkout # 0 THEN linkhp := hpos END;
  k := 0;
  WHILE k < olinep DO k := Ptout0(k) END;
  olinep := 0;
  INC(lead, dip.alss);
  a := dip.alss;
  dip.alss := 0;
  (* a link going on to the next line: its part on this one, as a Link
     even if it is \W's, as in the C *)
  (* the C writes a link that runs on past the line as a Link of the
     links list, a \W one too, naming the \T link of its number; poroff
     writes a ULink of its own (decision of 2026-12-10, Phase 7.7,
     chunk 4, #2b) *)
  IF linkout # 0 THEN
    IF linkU THEN PtLink(linkout, ulinks, "ULink")
    ELSE PtLink(linkout, links, "Link")
    END
  END;
  Put("n"); PutInt(b); Put(" "); PutInt(a); Put(0AX)  (* "be nice to
    chuck" *)
END Ptout;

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
  IF ascii & C.IsXFunc(i, C.Char) THEN
    (* -a: a .char character's text, in place of it *)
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
    IF ~xon & ~drawfcn THEN
      i := C.SetCbits(i, F.Ftrans(C.Fbits(i), C.Cbits(i)))
    END
  END;
  Pchar1(i)
END Pchar;

(* A character of a \! line *)
PROCEDURE Transparent(i: Tchar);
BEGIN
  tflg := TRUE; Pchar(i); tflg := FALSE
END Transparent;

(* Pages *)

(* newpage: page n begun, its fonts and size set again *)
PROCEDURE NewPage*(n: INTEGER);
VAR i: INTEGER; p: F.Pos; a: RoffAfm.Font; s: S.String;
BEGIN
  INC(realpage);
  Ptlead;
  vpos := 0;
  IF ascii THEN RETURN END;
  Put("p"); PutInt(n); Put(0AX);
  FOR i := 0 TO FT.nfonts DO
    p := F.pos[i];
    IF (p # NIL) & p.mounted THEN
      IF p.afmpos > 0 THEN
        a := p.afm;
        PutStr("x font "); PutInt(i); Put(" ");
        s := F.Name(FT.label[i]); PutStr(s^);
        Put(" "); s := RoffAfm.EncodePath(a.path^); PutStr(s^); Put(" ");
        PutInt(a.spec); Put(0AX);
        IF p.supply # NIL THEN Ptsupplyfont(a.fontname, p.supply) END
      ELSIF FT.label[i] # 0 THEN
        PutStr("x font "); PutInt(i); Put(" ");
        s := F.MapFt(F.Name(FT.label[i])); PutStr(s^); Put(0AX)
      END
    END
  END;
  Ptps;
  Ptfont;
  PtPaperSize;
  PtCut;
  Ptlocale(NIL)
END NewPage;

(* pttrailer *)
PROCEDURE Pttrailer*;
BEGIN
  PutStr("x trailer"); Put(0AX)
END Pttrailer;

(* dostop (t10.c): -s's stop, after its pages: the page ended (with a
   trailer unless nofeed), "x pause" for the postprocessor, and the
   output's state forgotten, so the next page sets it all again *)
PROCEDURE Dostop*(nofeed: BOOLEAN);
BEGIN
  IF ascii THEN RETURN END;
  Ptlead;
  vpos := 0;
  IF ~nofeed THEN Pttrailer END;
  Ptlead;
  PutStr("x pause"); Put(0AX);
  Flusho;
  W.mpts := 0; W.mfont := 0;
  Ptesc;
  esc := po;
  hpos := 0; vpos := 0
END Dostop;

(* done2's: the output ended *)
PROCEDURE Stop;
BEGIN
  Ptlead;
  IF ~ascii THEN PutStr("x stop"); Put(0AX) END;
  Flusho
END Stop;

PROCEDURE Mounted(pos: INTEGER; name, path: S.String; spec: INTEGER);
BEGIN
  Ptfpcmd(pos, name, path, spec)
END Mounted;

PROCEDURE Supplied(fontname, supply: S.String);
BEGIN
  Ptsupplyfont(fontname, supply)
END Supplied;

PROCEDURE RealPage*(): INTEGER;
BEGIN
  RETURN realpage
END RealPage;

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
      Outtp(i);
      IF C.Cbits(i) = 0AH THEN i := 0 ELSE i := I.Getch() END
    END
  END;
  DEC(I.copyf)
END CaseOutput;

(* ptinit's output, and the hooks of this layer; after TroffWidth's
   Init *)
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
  IF ~ascii THEN INC(esc, po - po1) END
END CasePo;

PROCEDURE Init*;
BEGIN
  F.mountedHook := Mounted; F.suppliedHook := Supplied;
  I.realpage := RealPage; I.stop := Stop;
  St.flusho := Flusho; St.dropOutput := DropOutput;
  T.transparent := Transparent; T.Set("output", CaseOutput);
  T.Set("po", CasePo);
  T.Set("lc_ctype", CaseLcCtype); T.Set("pi", CasePi);
  R.Enter(".lc_ctype", RegLcCtype);
  RoffDiag.closeOutput := ClosePipe;
  ctype := Locale();
  po := F.inch;  (* PO *)
  IF ascii THEN RETURN END;
  PutStr("x T "); PutStr(F.devname^); Put(0AX);
  PutStr("x res "); PutInt(F.inch); Put(" "); PutInt(N.hor); Put(" ");
  PutInt(N.vert); Put(0AX);
  PutStr("x init"); Put(0AX);
  Ptlocale(Locale())
END Init;

BEGIN
  obufp := 0; noOut := FALSE; toolate := FALSE; piped := NIL; ascii := FALSE; tflg := FALSE;
  print := 1;
  d := NewDiv();
  dip := d; ralss := 0; po := 0; po1 := 0;
  hpos := 0; vpos := 0; esc := 0; lead := 0; realpage := 0;
  anchors := NIL; links := NIL; ulinks := NIL;
  mediasize.flag := {}; trimat.flag := {}; bleedat.flag := {};
  cropat.flag := {};
  linkout := 0; linkU := FALSE; linkhp := 0; olt := NIL; nolt := 0; oltNext := FALSE;
  NEW(oline, LnSize); olinep := 0;
  mtrack := 0; mhorscale := 0; mzoom := 0; locale := NIL;
  hx := FALSE; xon := FALSE; drawfcn := FALSE
END TroffOut.
