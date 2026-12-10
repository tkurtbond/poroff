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

(* TroffOut: troff's output, ditroff. From n2.c: pchar, pchar1, outtp,
   oput, flusho, caseoutput; n5.c: casepo; t10.c: ptinit's header, ptout, ptout0, pnc, okern,
   pthorscale, pttrack, ptps, ptfont, ptfpcmd, ptlead, ptesc,
   ptsupplyfont, ptlocale, newpage, pttrailer and ptstop. CDDL, as they
   are.

   The output is kept in obuf, as the C keeps it, and written to
   standard output when it is full and at flusho: .ab drops what is
   not yet written, and a message is written after what came before
   it.

   The diversions: d is the page, and dip what the output goes to, the
   page or the diversion being made (TroffPage's .di). A diversion's
   text goes to its macro through its Def, where the C writes it at
   offset, the place it shares with everything that writes a text.

   Not here yet, each with the phase that brings it: -a's output
   (outascii, 7.7, with troff's command line), \X's XON ... XOFF and \D's
   drawing (7.7), .char's characters (CHAR, 7.7), .olt's (OLT), anchors
   and links (ANCHOR, LINKON, ..., 7.7), \Y (YON, 7.7), .papersize and
   .cropat's kin (ptpapersize, ptcut, 7.7), and -s's stops (dostop).
   html is never set. *)

IMPORT RoffOut, RoffReals, RoffAfm, RoffArgs, S := RoffStrings,
  C := TroffChars, I := TroffInput, Ma := TroffMacros, N := TroffNum,
  E := TroffEnv, Es := TroffEscapes, F := TroffFonts, W := TroffWidth,
  T := TroffMain, St := TroffStreams;

CONST
  ObufSz = 4096;  (* OBUFSZ *)
  LnSize = 680;  (* LNSIZE: oline's first size *)
  LaFact = 10000;  (* LAFACT: letter shapes in 1/LAFACT *)
  Nl = 10;
  NTrap* = 20;  (* NTRAP: the traps of a page or a diversion *)

TYPE
  Tchar = C.Tchar;
  Tchars = POINTER TO ARRAY OF Tchar;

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
  hpos, vpos: INTEGER;  (* where the output is on the page *)
  esc, lead: INTEGER;  (* the motions not yet output *)
  realpage: INTEGER;  (* the pages begun *)
  oline: Tchars;  (* the line being output *)
  olinep: INTEGER;
  mtrack: INTEGER;  (* the track the output has *)
  mhorscale: LONGREAL;  (* the horizontal scale it has *)
  mzoom: REAL;  (* the zoom it has *)
  locale: S.String;  (* ptlocale's lp *)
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
  IF ~noOut THEN RoffOut.Bytes(obuf, obufp); RoffOut.Flush END;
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

(* pnc: the character k, not ASCII, by its name: a device's, a
   PostScript name of the AFM font a, or its number on its font *)
PROCEDURE Pnc(k: INTEGER; a: RoffAfm.Font);
VAR j: INTEGER;
BEGIN
  IF k >= F.nchtab + 128 THEN
    j := k - F.nchtab - 128 - 32;
    IF (a # NIL) & (j >= 0) & (j < LEN(a.fitab^)) THEN j := a.fitab[j]
    ELSE j := -1
    END;
    IF (j >= 0) & (j < a.nchars) & (a.names # NIL) & (a.names[j] # NIL) THEN
      PutStr("CPS"); PutStr(a.names[j]^); Put(0AX)
    ELSE Put("N"); PutInt(k - (F.nchtab + 128)); Put(0AX)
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
    (* \X's: Phase 7.7. Its characters are dropped, to its XOFF. *)
    INC(p);
    WHILE (p < olinep) & (C.Cbits(oline[p]) # C.XOff) DO INC(p) END;
    IF p < olinep THEN INC(p) END;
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
    ELSIF f = C.LetSh THEN W.horscale := 1 + C.Sbits(i) / LaFact
    ELSIF f = C.NLetSh THEN W.horscale := 1 - C.Sbits(i) / LaFact
    END;
    (* INDENT moves a link's start; the links, anchors, \Y and .char's
       characters are Phase 7.7's *)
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
    IF (W.cs # 0) & (W.fmtchar = 0) THEN
      IF W.bd # 0 THEN INC(w, (W.bd - 1) * N.hor) END;
      (* C's /, toward 0 *)
      IF W.cs >= w THEN j := (W.cs - w) DIV 2 ELSE j := -((w - W.cs) DIV 2) END;
      w := W.cs - j;
      IF W.bd # 0 THEN DEC(w, (W.bd - 1) * N.hor) END
    END;
    IF C.IsZbit(i) THEN
      IF (W.cs # 0) & (W.fmtchar = 0) THEN w := -j ELSE w := 0 END;
      z := TRUE
    END
  END;
  INC(esc, j);
  IF k = C.DrawFcn THEN
    (* \D's drawing: Phase 7.7. It is skipped, to its end. *)
    IF esc # 0 THEN Ptesc END;
    j := p + 3;
    WHILE (j < olinep) & (C.Cbits(oline[j]) # C.DrawFcn) DO INC(j) END;
    RETURN j + 1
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
  IF (W.bd # 0) & (W.fmtchar = 0) THEN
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
PROCEDURE Ptout(i: Tchar);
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
  k := 0;
  WHILE k < olinep DO k := Ptout0(k) END;
  olinep := 0;
  INC(lead, dip.alss);
  a := dip.alss;
  dip.alss := 0;
  Put("n"); PutInt(b); Put(" "); PutInt(a); Put(0AX)  (* "be nice to
    chuck" *)
END Ptout;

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
  (* .olt's OLT, and .char's CHAR under -a: Phase 7.7 *)
  IF ascii THEN (* outascii: Phase 7.7 *) ELSE Ptout(i) END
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
    IF tflg THEN tab := F.trnttab ELSE tab := F.trtab END;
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
  FOR i := 0 TO F.nfonts DO
    p := F.pos[i];
    IF (p # NIL) & p.mounted THEN
      IF p.afmpos > 0 THEN
        a := p.afm;
        PutStr("x font "); PutInt(i); Put(" ");
        s := F.Name(p.label); PutStr(s^);
        Put(" "); s := RoffAfm.EncodePath(a.path^); PutStr(s^); Put(" ");
        PutInt(a.spec); Put(0AX);
        IF p.supply # NIL THEN Ptsupplyfont(a.fontname, p.supply) END
      ELSIF p.label # 0 THEN
        PutStr("x font "); PutInt(i); Put(" ");
        s := F.MapFt(F.Name(p.label)); PutStr(s^); Put(0AX)
      END
    END
  END;
  Ptps;
  Ptfont;
  (* ptpapersize and ptcut: Phase 7.7 *)
  Ptlocale(NIL)
END NewPage;

(* pttrailer *)
PROCEDURE Pttrailer*;
BEGIN
  PutStr("x trailer"); Put(0AX)
END Pttrailer;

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

PROCEDURE RealPage(): INTEGER;
BEGIN
  RETURN realpage
END RealPage;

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
  po := F.inch;  (* PO *)
  IF ascii THEN RETURN END;
  PutStr("x T "); PutStr(F.devname^); Put(0AX);
  PutStr("x res "); PutInt(F.inch); Put(" "); PutInt(N.hor); Put(" ");
  PutInt(N.vert); Put(0AX);
  PutStr("x init"); Put(0AX);
  Ptlocale(Locale())
END Init;

BEGIN
  obufp := 0; noOut := FALSE; ascii := FALSE; tflg := FALSE;
  print := 1;
  d := NewDiv();
  dip := d; ralss := 0; po := 0; po1 := 0;
  hpos := 0; vpos := 0; esc := 0; lead := 0; realpage := 0;
  NEW(oline, LnSize); olinep := 0;
  mtrack := 0; mhorscale := 0; mzoom := 0; locale := NIL;
  hx := FALSE; xon := FALSE; drawfcn := FALSE
END TroffOut.
