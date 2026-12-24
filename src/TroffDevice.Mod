MODULE TroffDevice;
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
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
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
(* TroffDevice: the device's commands that troff passes on in its
   output. From t6.c: getref, setanchor (\A), _setlink, setlink (\T),
   setulink (\W), setpapersize, casepapersize, casemediasize, cutat,
   casetrimat, casebleedat and casecropat; n5.c: setolt (\P); n4.c:
   the registers .A, .T, .V and .H. CDDL, as they are.

   \A, \T and \W each give an extended function, XFUNC, its number in
   the size bits, and keep its name in TroffOut's lists, which ptout0
   writes it from as an x X Anchor, Link or ULink. \P gives an OLT and
   its macro's name, which pchar1 keeps for newline to call once the
   line is output. \X and \Y are TroffEscapes's, their output
   TroffOut's. .papersize and its kin set what TroffOut writes at each
   page's beginning, and at once if a page has begun.

   Names in getref are read as the C reads them, each character cut to
   its low byte, and the delimiter compared by its low 32 bits, the C's
   int. A \T or \W read in a name ends the link, as in the C, which
   is in it while its name is read, and its byte joins the name. The C
   reads an unended name on past its line, getting newlines until
   realloc fails and troff dies; here the newline ends it, as it ends
   \X's (decision 11).

   A \W link running on past a line is written there as a ULink of
   its own, where the C writes a Link, naming the \T link of its
   number (the user's choice, 2026-12-10, #2b; TroffOut's ptout). *)

IMPORT S := RoffStrings, RoffDiag, C := TroffChars, I := TroffInput,
  Msg := TroffMsg, N := TroffNum, E := TroffEnv, Es := TroffEscapes,
  F := TroffFonts, R := TroffRegs, L := TroffLine, O := TroffOut,
  Dt := TroffDitOut,
  T := TroffMain, Cp := TroffCopy, Dev := TroffDev;

CONST
  Nl = 10;
  NC = 1024;  (* setpapersize's buffer, of NC chars *)

TYPE
  Tchar = C.Tchar;
  PaperSize = RECORD
    name: ARRAY 12 OF CHAR;
    width, height: INTEGER  (* in points *)
  END;

VAR
  papersizes: ARRAY 36 OF PaperSize;
  npapersizes: INTEGER;
  anchorCnt, linkCnt, ulinkCnt: INTEGER;  (* the names made: each
    function's static cnt *)
  linkin: INTEGER;  (* in a link, \T's or \W's: its number, -1 if it
    has no name; 0 if not in one *)
  dotT*: INTEGER;  (* the -T options given (nii.c's dotT), for .T *)

(* The low 32 bits of t: the C's int, which getref keeps a tchar in *)
PROCEDURE Low32(t: Tchar): Tchar;
BEGIN
  RETURN t MOD 100000000H
END Low32;

(* getref: \A's, \T's or \W's name, between delimiters, or NIL if the
   delimiter is 0 *)
PROCEDURE GetRef(): S.String;
VAR delim, c: Tchar; np, o: S.String; n, k: INTEGER;
BEGIN
  delim := I.Getxch();
  IF Low32(delim) = 0 THEN RETURN NIL END;
  NEW(np, 32); n := 0;
  LOOP
    c := I.Getxch();
    IF Low32(c) = 0 THEN
      IF C.Cbits(I.ch) = ORD(" ") THEN I.ch := 0; c := ORD(" ")
      ELSE Es.NoDelim(delim); EXIT
      END
    END;
    IF Low32(c) = Low32(delim) THEN EXIT END;
    (* the C reads on past a newline, getting newlines (nlflg) until
       realloc fails and troff crashes; the name ends there, as \X's
       does, and as groff's names do (decision 11) *)
    IF (C.Cbits(c) = Nl) OR I.abandoned THEN Es.NoDelim(delim); EXIT END;
    IF n + 1 >= LEN(np^) THEN
      NEW(o, 2 * LEN(np^));
      FOR k := 0 TO n - 1 DO o[k] := np[k] END;
      np := o
    END;
    np[n] := CHR(c MOD 100H); INC(n)
  END;
  np[n] := 0X;
  RETURN np
END GetRef;

(* A ref named name, numbered cnt, put first in the list r *)
PROCEDURE AddRef(VAR r: Dt.Ref; cnt: INTEGER; name: S.String);
VAR p: Dt.Ref;
BEGIN
  NEW(p); p.cnt := cnt; p.name := name; p.next := r; r := p
END AddRef;

(* setanchor: \A'name' *)
PROCEDURE SetAnchor(): Tchar;
VAR np: S.String;
BEGIN
  np := GetRef();
  IF np = NIL THEN RETURN Es.MkXFunc(C.Anchor, 0) END;
  INC(anchorCnt); AddRef(Dt.anchors, anchorCnt, np);
  RETURN Es.MkXFunc(C.Anchor, anchorCnt)
END SetAnchor;

(* _setlink: \T'name' or \W'name' begins a link, and the next \T or \W
   ends it, whichever began it *)
PROCEDURE SetLink0(VAR refs: Dt.Ref; on, off: INTEGER; VAR cnt: INTEGER)
  : Tchar;
VAR np: S.String; sv: INTEGER;
BEGIN
  sv := linkin;
  IF linkin = 0 THEN
    (* in a link already while its name is read, as in the C, so that a
       \T or \W in the name ends it, as link 1, and doesn't begin
       another *)
    linkin := 1;
    np := GetRef();
    IF np # NIL THEN
      INC(cnt); AddRef(refs, cnt, np);
      linkin := cnt;
      RETURN Es.MkXFunc(on, cnt)
    END;
    linkin := -1;
    RETURN Es.MkXFunc(on, 0)
  END;
  linkin := 0;
  IF sv > 0 THEN RETURN Es.MkXFunc(off, sv) END;
  RETURN Es.MkXFunc(off, 0)
END SetLink0;

PROCEDURE SetLink(): Tchar;
BEGIN
  RETURN SetLink0(Dt.links, C.LinkOn, C.LinkOff, linkCnt)
END SetLink;

PROCEDURE SetULink(): Tchar;
BEGIN
  RETURN SetLink0(Dt.ulinks, C.ULinkOn, C.ULinkOff, ulinkCnt)
END SetULink;

(* setolt: \P(xx, the macro xx called once the line is output *)
PROCEDURE SetOlt(): Tchar;
BEGIN
  Es.StoreRq(I.Getsn(TRUE));
  RETURN Es.MkXFunc(C.Olt, 0)
END SetOlt;

PROCEDURE Size(name: ARRAY OF CHAR; width, height: INTEGER);
BEGIN
  COPY(name, papersizes[npapersizes].name);
  papersizes[npapersizes].width := width;
  papersizes[npapersizes].height := height;
  INC(npapersizes)
END Size;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* setpapersize: .papersize, and .mediasize (media): the page's width
   and length, as two numbers or a name. It sets the page's length,
   its offset, and the lengths of the line and of .tl's title. *)
PROCEDURE SetPaperSize(media: BOOLEAN);
VAR c, x, y, n: INTEGER; buf: ARRAY NC OF CHAR; found: BOOLEAN;
BEGIN
  x := 0; y := 0;
  INC(I.lgf);  (* as in the C, left raised *)
  IF I.Skip(TRUE) THEN RETURN END;
  c := C.Cbits(I.ch);
  IF IsDigit(c) OR (c = ORD("(")) THEN
    x := N.Hatoi();
    IF ~N.nonumb THEN
      IF I.Skip(TRUE) THEN END;
      y := N.Hatoi()
    END;
    IF N.nonumb OR (x = 0) OR (y = 0) THEN RETURN END
  ELSE
    n := 0;
    REPEAT
      c := I.Getach();
      IF n + 1 < NC THEN buf[n] := CHR(c); INC(n) END
    UNTIL c = 0;
    buf[n] := 0X;
    found := FALSE; n := 0;
    WHILE ~found & (n < npapersizes) DO
      IF S.Equal(buf, papersizes[n].name) THEN
        x := papersizes[n].width * F.inch DIV 72;
        y := papersizes[n].height * F.inch DIV 72;
        found := TRUE
      END;
      INC(n)
    END;
    IF (x = 0) OR (y = 0) THEN
      Msg.Begin; RoffDiag.String("Unknown paper size "); RoffDiag.String(buf);
      Msg.End;
      RETURN
    END
  END;
  L.pl := y; L.defaultpl := y;
  IF L.NL() > L.pl THEN
    L.SetNL(L.pl);
    R.Watched(R.Get(R.NL))
  END;
  IF x > 6 * F.inch THEN O.po := F.inch ELSE O.po := x DIV 8 END;
  E.env.ll := x - 2 * O.po; E.env.ll1 := E.env.ll;
  E.env.lt := E.env.ll; E.env.lt1 := E.env.ll;
  E.SetNel;
  Dt.mediasize.val[2] := x; Dt.mediasize.val[3] := y;
  INCL(Dt.mediasize.flag, Dt.Given);
  IF media THEN INCL(Dt.mediasize.flag, Dt.Media) END;
  IF O.RealPage() # 0 THEN Dt.PtPaperSize END
END SetPaperSize;

PROCEDURE CasePaperSize;
BEGIN
  SetPaperSize(FALSE)
END CasePaperSize;

PROCEDURE CaseMediaSize;
BEGIN
  SetPaperSize(TRUE)
END CaseMediaSize;

(* cutat: .trimat's, .bleedat's or .cropat's box: four numbers, in
   points if they have no unit; the box left as it was if one is
   missing *)
PROCEDURE CutAt(VAR b: Dt.Box);
VAR c: ARRAY 4 OF INTEGER; i: INTEGER;
BEGIN
  FOR i := 0 TO 3 DO
    IF I.Skip(TRUE) THEN RETURN END;
    N.dfact := F.inch; N.dfactd := 72;
    c[i] := N.Inumb0();
    IF N.nonumb THEN RETURN END
  END;
  b.val := c;
  INCL(b.flag, Dt.Given);
  IF O.RealPage() # 0 THEN Dt.PtCut END
END CutAt;

PROCEDURE CaseTrimAt;
BEGIN
  CutAt(Dt.trimat)
END CaseTrimAt;

PROCEDURE CaseBleedAt;
BEGIN
  CutAt(Dt.bleedat)
END CaseBleedAt;

PROCEDURE CaseCropAt;
BEGIN
  CutAt(Dt.cropat)
END CaseCropAt;

(* n4.c's .A, .T, .V and .H: -a, the -T options given (dotT), and
   the device's vertical and horizontal resolutions. ascii is ASCII,
   1, under NROFF, and every other use of it in the code both devices
   share is under #ifndef NROFF, so on the terminal O.ascii stays FALSE
   and .A alone is 1. *)
PROCEDURE RegA(VAR v: R.Value);
BEGIN
  IF O.ascii OR Dev.dev.terminal THEN v.i := 1 END
END RegA;

PROCEDURE RegT(VAR v: R.Value); BEGIN v.i := dotT END RegT;
PROCEDURE RegV(VAR v: R.Value); BEGIN v.i := N.vert END RegV;
PROCEDURE RegH(VAR v: R.Value); BEGIN v.i := N.hor END RegH;

(* After the device's init: on the terminal, the registers and \O
   (n5.c's setolt, shared); \A, \T and \W are the terminal's, and the
   requests do nothing there (pt.h's casedummy) *)
PROCEDURE Init*;
BEGIN
  R.Enter(".A", RegA); R.Enter(".T", RegT);
  R.Enter(".V", RegV); R.Enter(".H", RegH);
  Cp.olt := SetOlt;
  IF Dev.dev.terminal THEN RETURN END;
  anchorCnt := 0; linkCnt := 0; ulinkCnt := 0; linkin := 0;
  Es.setanchor := SetAnchor; Es.setlink := SetLink;
  Es.setulink := SetULink;
  T.Set("papersize", CasePaperSize); T.Set("mediasize", CaseMediaSize);
  T.Set("trimat", CaseTrimAt); T.Set("bleedat", CaseBleedAt);
  T.Set("cropat", CaseCropAt)
END Init;

BEGIN
  dotT := 0; npapersizes := 0;
  Size("executive", 518, 756); Size("letter", 612, 792);
  (* the C has 992, 13.8 inches (PLAN.md, Phase 17.18) *)
  Size("legal", 612, 1008); Size("ledger", 1224, 792);
  Size("tabloid", 792, 1224);
  Size("a0", 2384, 3370); Size("a1", 1684, 2384); Size("a2", 1191, 1684);
  Size("a3", 842, 1191); Size("a4", 595, 842); Size("a5", 420, 595);
  Size("a6", 298, 420); Size("a7", 210, 298); Size("a8", 147, 210);
  Size("a9", 105, 147); Size("a10", 74, 105);
  Size("b0", 2835, 4008); Size("b1", 2004, 2835); Size("b2", 1417, 2004);
  Size("b3", 1000, 1417); Size("b4", 709, 1000); Size("b5", 499, 709);
  Size("b6", 354, 499); Size("b7", 249, 354); Size("b8", 176, 249);
  Size("b9", 125, 176); Size("b10", 87, 125);
  Size("c0", 2599, 3677); Size("c1", 1837, 2599); Size("c2", 1298, 1837);
  Size("c3", 918, 1298); Size("c4", 649, 918); Size("c5", 459, 649);
  Size("c6", 323, 459); Size("c7", 230, 323); Size("c8", 162, 230)
END TroffDevice.
