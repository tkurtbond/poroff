MODULE TroffDitOut;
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
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffDitOut: troff's output device, ditroff, under TroffTypeset.
   From t10.c: ptinit's header, ptout, ptout0, pnc, okern, pthorscale,
   pttrack, ptps, ptfont, ptfpcmd, ptlead, ptesc, ptsupplyfont,
   ptlocale, ptanchor, _ptlink, ptyon, ptpapersize, ptcut, newpage,
   pttrailer, ptstop and dostop; n1.c's casecf's copying (CopyFile);
   and what n5.c's casepo does under #ifndef NROFF. CDDL, as they are.

   The output both devices make, and its buffer, are TroffOut's; this
   module writes through it. The anchors and links, and the paper's
   boxes, are kept here, where the output needs them; TroffDevice
   makes them. *)

IMPORT RoffReals, RoffAfm, S := RoffStrings,
  C := TroffChars, I := TroffInput, Ma := TroffMacros, N := TroffNum,
  E := TroffEnv, Es := TroffEscapes, F := TroffFonts, W := TroffWidth,
  Cp := TroffCopy, CT := TroffCharTab, O := TroffOut,
  UnixFiles, UnixErrors, FT := TroffFontTab, RoffOut;

CONST
  LnSize = 680;  (* LNSIZE: oline's first size *)
  LaFact = 10000;  (* LAFACT: letter shapes in 1/LAFACT *)
  Nl = 10;
  Given* = 0;  Media* = 1;  (* a Box's flag *)

TYPE
  Tchar = C.Tchar;
  Tchars = POINTER TO ARRAY OF Tchar;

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
  hpos, vpos: INTEGER;  (* where the output is on the page *)
  esc, lead: INTEGER;  (* the motions not yet output *)
  oline: Tchars;  (* the line being output *)
  olinep: INTEGER;
  mtrack: INTEGER;  (* the track the output has *)
  mhorscale: LONGREAL;  (* the horizontal scale it has *)
  mzoom: REAL;  (* the zoom it has *)
  locale: S.String;  (* ptlocale's lp *)
  anchors*, links*, ulinks*: Ref;  (* \A's, \T's and \W's, the last
    made first *)
  mediasize*, trimat*, bleedat*, cropat*: Box;
  linkout: INTEGER;  (* the link being output: its number *)
  linkU: BOOLEAN;  (* it is a \W link, a ULink *)
  linkhp: INTEGER;  (* where it began, or where the line did *)

(* %d *)
PROCEDURE PutInt(n: INTEGER);
VAR dg: ARRAY 12 OF CHAR; i: INTEGER; m: LONGINT;
BEGIN
  m := n;
  IF m < 0 THEN O.Put("-"); m := -m END;
  i := 0;
  REPEAT dg[i] := CHR(ORD("0") + SHORT(m MOD 10)); INC(i); m := m DIV 10
  UNTIL m = 0;
  WHILE i > 0 DO DEC(i); O.Put(dg[i]) END
END PutInt;

(* %g *)
PROCEDURE PutG(x: LONGREAL);
VAR s: ARRAY 40 OF CHAR;
BEGIN
  RoffReals.G(x, s); O.PutStr(s)
END PutG;

(* The parts of the output *)

(* ptesc: the horizontal motion esc, made *)
PROCEDURE Ptesc;
BEGIN
  INC(hpos, esc);
  IF esc > 0 THEN
    O.Put("h");
    IF (esc >= 10) & (esc < 100) THEN
      O.Put(CHR(ORD("0") + esc DIV 10)); O.Put(CHR(ORD("0") + esc MOD 10))
    ELSE PutInt(esc)
    END
  ELSE O.PutStr("H"); PutInt(hpos); O.Put(0AX)
  END;
  esc := 0
END Ptesc;

(* ptlead: the vertical motion lead, made *)
PROCEDURE Ptlead*;
BEGIN
  INC(vpos, lead);
  IF ~O.ascii THEN O.Put("V"); PutInt(vpos); O.Put(0AX) END;
  lead := 0
END Ptlead;

(* pthorscale: the horizontal scale, if it changed, or always *)
PROCEDURE Pthorscale(always: BOOLEAN);
BEGIN
  IF (W.horscale # 0) OR (mhorscale # 0) THEN
    IF always OR (mhorscale # W.horscale) THEN
      O.PutStr("x X HorScale ");
      IF W.horscale # 0 THEN PutG(W.horscale) ELSE PutG(1.0) END;
      O.Put(0AX)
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
      O.PutStr("x X Track "); PutInt(t); O.Put(0AX)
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
    O.PutStr("s-23 "); PutG(s); O.Put(0AX)
  ELSE O.Put("s"); PutInt(SHORT(ENTIER(s))); O.Put(0AX)
  END;
  W.mpts := W.xpts; mzoom := z;
  Pttrack(FALSE); Pthorscale(FALSE)
END Ptps;

(* ptfont: the font xfont *)
PROCEDURE Ptfont;
BEGIN
  W.mfont := W.xfont;
  O.Put("f"); PutInt(W.xfont); O.Put(0AX);
  mtrack := 0;
  Pttrack(TRUE); Pthorscale(TRUE)
END Ptfont;

(* ptfpcmd: the font name, at f, from path with the spec flags *)
PROCEDURE Ptfpcmd(f: INTEGER; name, path: S.String; flags: INTEGER);
BEGIN
  IF O.ascii THEN RETURN END;
  O.PutStr("x font "); PutInt(f); O.Put(" "); O.PutStr(name^);
  IF path # NIL THEN
    O.Put(" "); O.PutStr(path^);
    IF flags # 0 THEN O.Put(" "); PutInt(flags) END
  END;
  O.Put(0AX);
  Ptfont  (* "make sure that it gets noticed" *)
END Ptfpcmd;

(* ptsupplyfont: the font file the postprocessor is to supply *)
PROCEDURE Ptsupplyfont(fontname, file: S.String);
BEGIN
  IF O.ascii THEN RETURN END;
  O.PutStr("x X SupplyFont "); O.PutStr(fontname^); O.Put(" ");
  O.PutStr(file^); O.Put(0AX)
END Ptsupplyfont;

(* ptlocale: the locale cp kept, if not NIL; written if a page has
   begun and the device asks for it *)
PROCEDURE Ptlocale(cp: S.String);
BEGIN
  IF cp # NIL THEN locale := cp END;
  IF O.ascii OR (O.realpage = 0) OR (locale = NIL) OR ~F.dev.lcCtype THEN
    RETURN
  END;
  O.PutStr("x X LC_CTYPE "); O.PutStr(locale^); O.Put(0AX)
END Ptlocale;

(* casecf's output: the file fd's bytes put straight into the output,
   once the line is broken (TroffFileReqs) and the output brought to
   the page offset, the size and the font. The C writes them past
   no_out, as here. *)
PROCEDURE CopyFile*(fd: LONGINT);
VAR buf: ARRAY 512 OF CHAR; n: LONGINT; err: UnixErrors.Error;
BEGIN
  hpos := O.po; esc := E.env.un;
  Ptesc; Ptlead; Ptps; Ptfont; O.Flusho;
  WHILE UnixFiles.Read(fd, buf, 0, LEN(buf), n, err) & (n > 0) DO
    RoffOut.Bytes(buf, n)
  END;
  RoffOut.Flush
END CopyFile;

(* ptpapersize: .papersize's or .mediasize's size *)
PROCEDURE PtPaperSize*;
BEGIN
  IF O.ascii OR (mediasize.flag = {}) THEN RETURN END;
  O.PutStr("x X PaperSize "); PutInt(mediasize.val[2]); O.Put(" ");
  PutInt(mediasize.val[3]); O.Put(" ");
  IF Media IN mediasize.flag THEN O.Put("1") ELSE O.Put("0") END;
  O.Put(0AX)
END PtPaperSize;

PROCEDURE Cut1(name: ARRAY OF CHAR; VAR b: Box);
VAR k: INTEGER;
BEGIN
  IF b.flag # {} THEN
    O.PutStr("x X "); O.PutStr(name);
    FOR k := 0 TO 3 DO O.Put(" "); PutInt(b.val[k]) END;
    O.Put(0AX)
  END
END Cut1;

(* ptcut: .trimat's, .bleedat's and .cropat's boxes *)
PROCEDURE PtCut*;
BEGIN
  IF O.ascii THEN RETURN END;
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
  IF O.ascii THEN RETURN END;
  r := FindRef(anchors, n);
  IF r # NIL THEN
    O.PutStr("x X Anchor "); PutInt(vpos + lead - E.env.lss); O.Put(",");
    PutInt(hpos + esc); O.Put(" "); O.PutStr(r.name^); O.Put(0AX)
  END
END PtAnchor;

(* _ptlink: the link n of the list r, a Link or a ULink: its box, from
   where it began to where the output is, a point under the base line to
   8/10 of the size above it *)
PROCEDURE PtLink(n: INTEGER; r: Ref; type: ARRAY OF CHAR);
BEGIN
  IF O.ascii THEN RETURN END;
  r := FindRef(r, n);
  IF r # NIL THEN
    O.PutStr("x X "); O.PutStr(type); O.Put(" ");
    PutInt(linkhp); O.Put(","); PutInt(vpos + F.inch DIV 72); O.Put(",");
    PutInt(hpos + esc); O.Put(","); PutInt(vpos - E.env.pts * 8 DIV 10);
    O.Put(" "); O.PutStr(r.name^); O.Put(0AX)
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
      O.PutStr("CPS"); O.PutStr(a.names[j]^); O.Put(0AX)
    ELSE O.Put("N"); PutInt(k - (FT.nchtab + 128)); O.Put(0AX)
    END
  ELSE
    O.Put("C");
    (* the empty name after the device's points, in the C's chtab, at
       chname's start: the device's first name (\N'-1') *)
    IF k - 128 < F.dev.nnames THEN O.PutStr(F.dev.names[k - 128]^)
    ELSIF F.dev.nnames > 0 THEN O.PutStr(F.dev.names[0]^)
    END;
    O.Put(0AX)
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
    O.Put("D"); O.Put(CHR(c)); O.Put(" "); PutInt(dx); O.Put(0AX);  (* dx is the
      diameter *)
    INC(hpos, dx)
  ELSIF (c = ORD(C.DrawEllipse)) OR (c = ORD(C.DrawEllipseFi)) THEN
    O.Put("D"); O.Put(CHR(c)); O.Put(" "); PutInt(dx); O.Put(" "); PutInt(dy);
    O.Put(0AX);
    INC(hpos, dx)
  ELSIF c = ORD(C.DrawLine) THEN
    IF p + 2 < e THEN k := C.Cbits(oline[p + 2]) ELSE k := ORD(".") END;
    O.PutStr("Dl "); PutInt(dx); O.Put(" "); PutInt(dy); O.Put(" ");
    IF k < 128 THEN O.Put(CHR(k))
    ELSIF k - 128 < F.dev.nnames THEN O.PutStr(F.dev.names[k - 128]^)
    ELSIF F.dev.nnames > 0 THEN O.PutStr(F.dev.names[0]^)
    END;
    O.Put(0AX);
    INC(hpos, dx); INC(vpos, dy)
  ELSIF c = ORD(C.DrawArc) THEN
    dx2 := Arg(5); dy2 := Arg(6);
    O.PutStr("Da "); PutInt(dx); O.Put(" "); PutInt(dy); O.Put(" ");
    PutInt(dx2); O.Put(" "); PutInt(dy2); O.Put(0AX);
    INC(hpos, dx + dx2); INC(vpos, dy + dy2)
  ELSE
    (* a spline, or "something else; copy it like spline" *)
    O.Put("D"); O.Put(CHR(c MOD 100H)); O.Put(" "); PutInt(dx); O.Put(" "); PutInt(dy);
    INC(hpos, dx); INC(vpos, dy);
    IF e > p + 4 THEN
      n := 5;
      WHILE p + n < e DO
        dx := Arg(n); dy := Arg(n + 1);
        O.Put(" "); PutInt(dx); O.Put(" "); PutInt(dy);
        INC(hpos, dx); INC(vpos, dy);
        INC(n, 2)
      END
    END;
    O.Put(0AX)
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
  O.PutStr("x X ");
  Ma.OpenText(r, m);
  nl := 0;
  c := Ma.Read(r);
  WHILE c # 0 DO
    IF C.Cbits(c) # Nl THEN
      WHILE nl > 0 DO O.Put(0AX); O.Put("+"); DEC(nl) END;
      O.Outascii(c)
    ELSE INC(nl)
    END;
    c := Ma.Read(r)
  END;
  WHILE nl > 1 DO O.Put(0AX); O.Put("+"); DEC(nl) END;
  O.Put(0AX)
END PtYon;

PROCEDURE ^ Ptout0(p: INTEGER): INTEGER;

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
  O.PcharText(n);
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
    O.PutStr("x X ");
    (* "not guaranteed of finding a XOFF if a word overflow error
       occured, so also bound this loop by olinep" *)
    INC(p);
    WHILE (p < olinep) & (C.Cbits(oline[p]) # C.XOff) DO
      O.Outascii(oline[p]); INC(p)
    END;
    O.Put(0AX);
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
      O.PutStr("x H -23 "); PutG(r); O.Put(0AX)
    ELSE O.PutStr("x H "); PutInt(j); O.Put(0AX)
    END;
    RETURN p + 1
  END;
  IF k = C.Slant THEN
    IF I.xflag # 0 THEN
      W.xfont := C.Fbits(i);
      IF W.xfont # W.mfont THEN Ptfont END
    END;
    O.PutStr("x S "); PutInt(C.Sbits(i) - 180); O.Put(0AX);
    RETURN p + 1
  END;
  IF k = C.WordSp THEN O.Put("w"); RETURN p + 1 END;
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
      O.Put(CHR(ORD("0") + esc DIV 10)); O.Put(CHR(ORD("0") + esc MOD 10));
      O.Put(CHR(k));
      INC(hpos, esc); esc := 0
    ELSE
      IF esc # 0 THEN Ptesc END;
      O.Put("c"); O.Put(CHR(k)); O.Put(0AX)
    END
  ELSE
    IF esc # 0 THEN Ptesc END;
    Pnc(k, a)
  END;
  IF (W.bd # 0) & (Cp.fmtchar = 0) THEN
    DEC(W.bd, N.hor);
    INC(esc, W.bd);
    IF esc # 0 THEN Ptesc END;
    IF k < 128 THEN O.Put("c"); O.Put(CHR(k)); O.Put(0AX) ELSE Pnc(k, a) END;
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
  hpos := O.po;  (* the C's "???" *)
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
  b := O.dip.blss + E.env.lss;
  INC(lead, O.dip.blss + E.env.lss);
  O.dip.blss := 0;
  IF linkout # 0 THEN linkhp := hpos END;
  k := 0;
  WHILE k < olinep DO k := Ptout0(k) END;
  olinep := 0;
  INC(lead, O.dip.alss);
  a := O.dip.alss;
  O.dip.alss := 0;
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
  O.Put("n"); PutInt(b); O.Put(" "); PutInt(a); O.Put(0AX)  (* "be nice to
    chuck" *)
END Ptout;

(* Pages *)

(* newpage: page n begun, its fonts and size set again *)
PROCEDURE NewPage*(n: INTEGER);
VAR i: INTEGER; p: F.Pos; a: RoffAfm.Font; s: S.String;
BEGIN
  INC(O.realpage);
  Ptlead;
  vpos := 0;
  IF O.ascii THEN RETURN END;
  O.Put("p"); PutInt(n); O.Put(0AX);
  FOR i := 0 TO FT.nfonts DO
    p := F.pos[i];
    IF (p # NIL) & p.mounted THEN
      IF p.afmpos > 0 THEN
        a := p.afm;
        O.PutStr("x font "); PutInt(i); O.Put(" ");
        s := F.Name(FT.label[i]); O.PutStr(s^);
        O.Put(" "); s := RoffAfm.EncodePath(a.path^); O.PutStr(s^); O.Put(" ");
        PutInt(a.spec); O.Put(0AX);
        IF p.supply # NIL THEN Ptsupplyfont(a.fontname, p.supply) END
      ELSIF FT.label[i] # 0 THEN
        O.PutStr("x font "); PutInt(i); O.Put(" ");
        s := F.MapFt(F.Name(FT.label[i])); O.PutStr(s^); O.Put(0AX)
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
  O.PutStr("x trailer"); O.Put(0AX)
END Pttrailer;

(* dostop (t10.c): -s's stop, after its pages: the page ended (with a
   trailer unless nofeed), "x pause" for the postprocessor, and the
   output's state forgotten, so the next page sets it all again *)
PROCEDURE Dostop*(nofeed: BOOLEAN);
BEGIN
  IF O.ascii THEN RETURN END;
  Ptlead;
  vpos := 0;
  IF ~nofeed THEN Pttrailer END;
  Ptlead;
  O.PutStr("x pause"); O.Put(0AX);
  O.Flusho;
  W.mpts := 0; W.mfont := 0;
  Ptesc;
  esc := O.po;
  hpos := 0; vpos := 0
END Dostop;

(* done2's: the output ended *)
PROCEDURE Stop;
BEGIN
  Ptlead;
  IF ~O.ascii THEN O.PutStr("x stop"); O.Put(0AX) END;
  O.Flusho
END Stop;

PROCEDURE Mounted(pos: INTEGER; name, path: S.String; spec: INTEGER);
BEGIN
  Ptfpcmd(pos, name, path, spec)
END Mounted;

PROCEDURE Supplied(fontname, supply: S.String);
BEGIN
  Ptsupplyfont(fontname, supply)
END Supplied;
(* casepo's motion: the next line moves to the new page offset *)
PROCEDURE PoMoved(dx: INTEGER);
BEGIN
  IF ~O.ascii THEN INC(esc, dx) END
END PoMoved;

(* ptinit's output, and the hooks of this device; after TroffOut's
   Init *)
PROCEDURE Init*;
BEGIN
  F.mountedHook := Mounted; F.suppliedHook := Supplied;
  I.stop := Stop;
  O.ptlocale := Ptlocale; O.poMoved := PoMoved;
  O.po := F.inch;  (* PO *)
  IF O.ascii THEN RETURN END;
  O.PutStr("x T "); O.PutStr(F.devname^); O.Put(0AX);
  O.PutStr("x res "); PutInt(F.inch); O.Put(" "); PutInt(N.hor); O.Put(" ");
  PutInt(N.vert); O.Put(0AX);
  O.PutStr("x init"); O.Put(0AX);
  Ptlocale(O.Locale())
END Init;

BEGIN
  hpos := 0; vpos := 0; esc := 0; lead := 0;
  anchors := NIL; links := NIL; ulinks := NIL;
  mediasize.flag := {}; trimat.flag := {}; bleedat.flag := {};
  cropat.flag := {};
  linkout := 0; linkU := FALSE; linkhp := 0;
  NEW(oline, LnSize); olinep := 0;
  mtrack := 0; mhorscale := 0; mzoom := 0; locale := NIL
END TroffDitOut.
