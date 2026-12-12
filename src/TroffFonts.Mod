MODULE TroffFonts;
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
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t10.c	1.98 (gritter) 8/19/08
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

(* TroffFonts: troff's font positions, what is mounted on them and the
   tables troff keeps for each, and the requests that mount fonts. From
   t10.c: growfonts, ptinit's reading of the device and its fonts,
   specnames and findch; t6.c: setfp, nextfp, findft, casefp, casefps,
   onefont, getfontpath, checkenminus, loadafm and tr2un; afm.c: makefont;
   n9.c: morechars. CDDL, as they are.

   The C keeps a table for each thing a position has (fontbase, fontab,
   fitab, fontlab, bdtab, ...), indexed by position; here a position is
   one record, Pos, holding them all. The C's fontbase[f] # NULL is
   pos[f].mounted.

   The character tables that grow with NCHARS (morechars) are here too:
   trtab and trnttab (.tr's), and each position's fitab and ftr. The
   width cache, TroffWidth's, grows as it finds them longer.

   A position keeps the ligatures its font has; TroffLig's tables of
   them are set, as the C's setlig sets them, through the setlig hook
   when a font is mounted. The kerning pairs of .kernpair (t6.c's
   ktable, kadd, klook's search and kzap) are here too, for kzap undoes
   a position's when a font is mounted there. *)

IMPORT UnixErrors, UnixFiles, S := RoffStrings, RoffArgs, RoffDiag,
  RoffInput, RoffDev, RoffAfm, RoffFontMap, RoffUnimap,
  RoffOtf,  (* not called: it makes itself RoffAfm's OpenType reader *)
  C := TroffChars, I := TroffInput, Msg := TroffMsg, Nm := TroffNames,
  N := TroffNum, Ma := TroffMacros;

CONST
  NFont = 10;  (* the positions there are to begin with, past 0 *)
  ExtraFont = 500;  (* EXTRAFONT: position 0's room, with its tables *)
  FontSize = 36;  (* sizeof(struct Font), which ptinit takes from it *)
  FirstNChars = 1024;  (* NCHARS before morechars grows it *)
  Kprime = 1021;  (* kprime: .kernpair's buckets *)

TYPE
  String = S.String;
  Ints* = RoffDev.Ints;
  Read = POINTER TO ReadDesc;

  (* .track's: tracktab *)
  Track* = RECORD s1*, n1*, s2*, n2*: INTEGER END;

  (* a font position: fontbase[f] (the struct Font of the font mounted
     there) and the tables troff keeps by position *)
  Pos* = POINTER TO PosDesc;
  PosDesc* = RECORD
    mounted*: BOOLEAN;  (* fontbase[f] # NULL *)
    label*: INTEGER;  (* the font's name, as a request's: fontlab *)
    (* the struct Font *)
    nwfont*: INTEGER;  (* the entries in width, kern and code *)
    special*: BOOLEAN;  (* specfont *)
    ligatures*: SET;  (* ligfont, of RoffDev.LFF .. LFFL *)
    kernfont*: INTEGER;  (* kerning less than this is none; -1, none *)
    afmpos*: INTEGER;  (* 1 + afm's place in the fonts read, or 0 *)
    spacewidth*, cspacewidth*: INTEGER;  (* cspacewidth -1: none set *)
    afm*: RoffAfm.Font;  (* afmtab[afmpos-1], or NIL *)
    supply*: String;  (* the font file to supply, encoded, or NIL *)
    (* fontab, kerntab, codetab: by the font's characters *)
    width*, kern*, code*: Ints;
    fitab*: Ints;  (* by character code - 32: its place in the tables *)
    ftr*: Ints;  (* .ftr's: ftrtab, by character code *)
    bd*, cs*, ccs*: INTEGER;  (* .bd, .cs's width and its size *)
    zoom*: REAL;  (* .fzoom, 0 for none *)
    fallback*: Ints;  (* .fallback's fonts, ending in 0, or NIL *)
    track*: Track;
    (* .lhang's, .rhang's, .kernafter's and .kernbefore's: lhangtab,
       rhangtab, kernafter and kernbefore, by character code, in
       thousandths of an em made device units; NIL for none set. The
       C's are NCHARS long when made, and not grown by morechars, so
       it reads and writes past them for a character made after
       (decision 11): here they grow to be written, and a code past
       one's end has 0. *)
    lhang*, rhang*, kernafter*, kernbefore*: Ints;
    read: Read  (* the AFM read, whose kernfont is this one's, or NIL *)
  END;
  Positions = POINTER TO ARRAY OF Pos;

  (* a font loadafm loaded: afmtab's entry. The C's afmtab entry is the
     struct Font of the position it was loaded at, so a font loaded
     again (by its path and spec) begins with that entry's kernfont;
     the rest of the font is the same, and shared. *)
  ReadDesc = RECORD
    path: String;
    spec: INTEGER;
    a: RoffAfm.Font;
    kernfont: INTEGER;
    next: Read
  END;

  (* a pair of .kernpair: c on the font cf then d on df, kerned by n;
     the C's struct knode, whose c and d are the tchars of the two
     characters with their fonts *)
  Knode = POINTER TO KnodeDesc;
  KnodeDesc = RECORD
    c, cf, d, df, n: INTEGER;
    zapped: BOOLEAN;  (* kzap's n = INT_MAX *)
    next: Knode
  END;

  (* ptfpcmd and ptsupplyfont, the output's (Phase 7.5, chunk 2) *)
  Mounted* = PROCEDURE (pos: INTEGER; name, path: String; spec: INTEGER);
  Supplied* = PROCEDURE (fontname, supply: String);
  Zapper* = PROCEDURE (spaceOnly: BOOLEAN);

VAR
  pos-: Positions;  (* by position, 0 .. Nfont - 1 *)
  nfonts*: INTEGER;  (* the last position used *)
  initbd*: INTEGER;  (* -u: initbdtab[3] *)
  smnt*: INTEGER;  (* the special font's position, or 0 *)
  sbold*: INTEGER;  (* the font .bd S makes bold, or 0 *)
  dev-: RoffDev.Device;
  fontdir-, devname-: String;  (* fontfile, devname *)
  fontmap: RoffFontMap.Map;  (* the device's FONTMAP, or NIL *)
  pstab-: Ints;  (* the sizes, in units, ending in 0 *)
  nchtab-: INTEGER;  (* the device's names, and an empty one after *)
  inch*, unitwidth-: INTEGER;  (* Inch, Unitwidth *)
  nchars-: INTEGER;  (* NCHARS *)
  trtab*, trnttab*: Ints;  (* .tr's and .trnt's, by character code *)
  trintab*: Ints;  (* .trin's, the other way: the code .asciify gives
    back for a translated one, 0 for none *)
  codes: RoffAfm.Codes;  (* troff's codes for PostScript names *)
  reads: Read;  (* the fonts read, last first: afmtab *)
  ktable: POINTER TO ARRAY OF Knode;  (* .kernpair's, or NIL *)
  nafm: INTEGER;  (* the fonts read *)
  (* specnames' characters *)
  cHyphen*, cEmdash*, cEndash*, cRule*, cMinus*, cFi*, cFl*, cFf*,
  cFfi*, cFfl*, cAcute*, cGrave*, cUnder*, cRooten*, cBoxrule*,
  cLefthand*, cDagger*: INTEGER;
  mountedHook*: Mounted;  (* ptfpcmd, once a page has begun *)
  suppliedHook*: Supplied;  (* ptsupplyfont, likewise *)
  zapwcache*: Zapper;  (* TroffWidth's *)
  setlig*: PROCEDURE (f: INTEGER);  (* TroffLig's: f's ligatures those
    of its font *)

PROCEDURE NewInts(n, fill: INTEGER): Ints;
VAR t: Ints; i: INTEGER;
BEGIN
  NEW(t, n);
  FOR i := 0 TO n - 1 DO t[i] := fill END;
  RETURN t
END NewInts;

(* t made n long, the new entries the identity if ident, else 0 *)
PROCEDURE GrowInts(t: Ints; n: INTEGER; ident: BOOLEAN): Ints;
VAR u: Ints; i, m: INTEGER;
BEGIN
  IF (t = NIL) OR (LEN(t^) >= n) THEN RETURN t END;
  m := SHORT(LEN(t^));
  NEW(u, n);
  FOR i := 0 TO m - 1 DO u[i] := t[i] END;
  FOR i := m TO n - 1 DO
    IF ident THEN u[i] := i ELSE u[i] := 0 END
  END;
  RETURN u
END GrowInts;

(* The identity, nchars long: a new ftrtab *)
PROCEDURE Identity(): Ints;
VAR t: Ints; i: INTEGER;
BEGIN
  NEW(t, nchars);
  FOR i := 0 TO nchars - 1 DO t[i] := i END;
  RETURN t
END Identity;

(* growfonts: room for positions 0 .. n - 1 *)
PROCEDURE Grow(n: INTEGER);
VAR p: Positions; i, m: INTEGER;
BEGIN
  IF pos = NIL THEN m := 0 ELSE m := SHORT(LEN(pos^)) END;
  IF n <= m THEN RETURN END;
  NEW(p, n);
  FOR i := 0 TO m - 1 DO p[i] := pos[i] END;
  FOR i := m TO n - 1 DO
    NEW(p[i]);
    p[i].mounted := FALSE; p[i].label := 0; p[i].nwfont := 0;
    p[i].special := FALSE; p[i].ligatures := {}; p[i].kernfont := 0;
    p[i].afmpos := 0; p[i].spacewidth := 0; p[i].cspacewidth := 0;
    p[i].afm := NIL; p[i].supply := NIL;
    p[i].width := NIL; p[i].kern := NIL; p[i].code := NIL;
    p[i].fitab := NIL; p[i].ftr := Identity();
    p[i].bd := 0; p[i].cs := 0; p[i].ccs := 0; p[i].zoom := 0;
    p[i].fallback := NIL;
    p[i].track.s1 := 0; p[i].track.n1 := 0;
    p[i].track.s2 := 0; p[i].track.n2 := 0;
    p[i].lhang := NIL; p[i].rhang := NIL;
    p[i].kernafter := NIL; p[i].kernbefore := NIL; p[i].read := NIL
  END;
  pos := p
END Grow;

(* morechars: the character tables made long enough for codes below n *)
PROCEDURE MoreChars*(n: INTEGER);
VAR nnc, i: INTEGER;
BEGIN
  IF n <= nchars THEN RETURN END;
  nnc := FirstNChars;
  WHILE nnc <= n DO nnc := nnc * 2 END;
  trtab := GrowInts(trtab, nnc, TRUE);
  trnttab := GrowInts(trnttab, nnc, TRUE);
  trintab := GrowInts(trintab, nnc, FALSE);
  I.GchGrow(nnc);
  FOR i := 0 TO nfonts DO
    pos[i].fitab := GrowInts(pos[i].fitab, nnc, FALSE);
    pos[i].ftr := GrowInts(pos[i].ftr, nnc, TRUE)
  END;
  nchars := nnc
END MoreChars;

(* ps2cc: troff's number for the PostScript name, given the next if
   it has none and create, else 0 (_ps2cc) *)
PROCEDURE PsCode*(name-: ARRAY OF CHAR; create: BOOLEAN): INTEGER;
BEGIN
  IF create THEN RETURN RoffAfm.CodeOf(codes, name) END;
  RETURN RoffAfm.FindCode(codes, name)
END PsCode;

(* ftrans: c as .ftr translates it on f (twice, as the C does) *)
PROCEDURE Ftrans*(f, c: INTEGER): INTEGER;
VAR t: Ints;
BEGIN
  IF (f >= 0) & (f <= nfonts) THEN
    t := pos[f].ftr;
    (* the C reads past ftrtab of a position past nfonts when it was
       made, which morechars didn't grow; such entries are the
       identity (decision 11) *)
    IF (c >= 0) & (c < LEN(t^)) THEN c := t[c] END;
    IF (c >= 0) & (c < LEN(t^)) THEN c := t[c] END
  END;
  RETURN c
END Ftrans;

(* fitab[f][i]: the place in f's tables of the character i + 32, or 0 *)
PROCEDURE Fitab*(f, i: INTEGER): INTEGER;
VAR t: Ints;
BEGIN
  t := pos[f].fitab;
  IF (t # NIL) & (i >= 0) & (i < LEN(t^)) THEN RETURN t[i] END;
  RETURN 0
END Fitab;

(* tr2un: the Unicode character the troff character i is in font f, or
   -1. A code below 128 is itself (below 32, none); another is looked
   for in the font's AFM: its unitab, then its glyph's name in the
   names Unicode knows. The C reads fontbase[f], fitab and nametab with
   no check of f or i; here a position not mounted, or an entry past
   its table, has none (decision 11). *)
PROCEDURE Tr2un*(i, f: INTEGER): INTEGER;
VAR a: RoffAfm.Font; n, u: INTEGER; c: LONGINT;
BEGIN
  IF i < 32 THEN RETURN -1
  ELSIF i < 128 THEN RETURN i
  END;
  IF (f >= 0) & (f <= nfonts) & pos[f].mounted & (pos[f].afmpos > 0)
      & (pos[f].afm # NIL) THEN
    a := pos[f].afm;
    u := RoffAfm.Unicode(a, i);
    IF u # 0 THEN RETURN u END;
    IF i - 32 >= nchtab + 128 THEN DEC(i, nchtab + 128) END;
    n := RoffAfm.Fitab(a, i - 32);
    IF (n < a.nchars) & (a.names # NIL) & (n >= 0) & (n < LEN(a.names^))
        & (a.names[n] # NIL) THEN
      c := RoffUnimap.Code(a.names[n]^);
      IF c >= 0 THEN RETURN SHORT(c) END
    END
  END;
  RETURN -1
END Tr2un;

(* The name of the font rq, as a request's: macname *)
PROCEDURE Name*(rq: INTEGER): String;
BEGIN
  RETURN Nm.Name(rq)
END Name;

(* Reporting, for the font readers *)

PROCEDURE Report(msg-: ARRAY OF CHAR);
BEGIN
  Msg.Begin; RoffDiag.String(msg); Msg.End
END Report;

PROCEDURE Report2(a-, b-: ARRAY OF CHAR);
BEGIN
  Msg.Begin; RoffDiag.String(a); RoffDiag.String(b); Msg.End
END Report2;

(* access(path, 0) = 0, as near as reading it can tell *)
PROCEDURE Exists(path-: ARRAY OF CHAR): BOOLEAN;
VAR fd: LONGINT; err: UnixErrors.Error;
BEGIN
  IF UnixFiles.OpenRead(path, {}, fd, err) THEN
    UnixFiles.Close(fd); RETURN TRUE
  END;
  RETURN FALSE
END Exists;

(* The file at path, its bytes and then a 0X; FALSE if it can't be
   read *)
PROCEDURE Slurp(path-: ARRAY OF CHAR; VAR buf: String; VAR n: LONGINT): BOOLEAN;
VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR; a: String;
  i: LONGINT;
BEGIN
  IF ~RoffInput.Open(path, r, err) THEN RETURN FALSE END;
  NEW(buf, 256); n := 0;
  WHILE RoffInput.Read(r, ch) DO
    IF n + 1 >= LEN(buf^) THEN
      a := buf; NEW(buf, 2 * LEN(a^));
      FOR i := 0 TO n - 1 DO buf[i] := a[i] END
    END;
    buf[n] := ch; INC(n)
  END;
  buf[n] := 0X;
  RoffInput.Close(r);
  RETURN TRUE
END Slurp;

(* specnames and findch: the characters troff knows by name *)

(* findch: the code of the device's name s, or 0 *)
PROCEDURE FindCh*(s-: ARRAY OF CHAR): INTEGER;
VAR i: INTEGER;
BEGIN
  (* nchtab counts an empty name after the device's, which makedev
     points at the first; it is never the one found *)
  FOR i := 0 TO dev.nnames - 1 DO
    IF dev.names[i]^ = s THEN RETURN i + 128 END
  END;
  RETURN 0
END FindCh;

PROCEDURE SpecNames;
BEGIN
  cHyphen := FindCh("hy"); cEmdash := FindCh("em");
  cEndash := FindCh("en"); cRule := FindCh("ru");
  cMinus := FindCh("\-"); cFi := FindCh("fi"); cFl := FindCh("fl");
  cFf := FindCh("ff"); cFfi := FindCh("Fi"); cFfl := FindCh("Fl");
  cAcute := FindCh("aa"); cGrave := FindCh("ga");
  cUnder := FindCh("ul"); cRooten := FindCh("rn");
  cBoxrule := FindCh("br"); cLefthand := FindCh("lh");
  cDagger := FindCh("dg");
  (* MINUS and its kin: \-, \', \` and \_ in copy mode and \U *)
  Ma.minus := cMinus; Ma.acute := cAcute; Ma.grave := cGrave;
  Ma.under := cUnder
END SpecNames;

(* Mounting *)

(* .kernpair's pairs *)

(* khash: a pair's bucket. The C's multiplies the two tchars; which
   bucket a pair is in changes nothing found, as a bucket's pairs are
   searched for the very pair. *)
PROCEDURE Khash(c, cf, d, df: INTEGER): INTEGER;
VAR h: HUGEINT;
BEGIN
  h := ((LONG(c) * 64 + cf) * 65599 + LONG(d) * 64 + df) MOD Kprime;
  RETURN SHORT(SHORT(h))
END Khash;

(* kadd: c on cf then d on df kerned by n, in device units; the pair
   added last is the one found *)
PROCEDURE Kadd*(c, cf, d, df, n: INTEGER);
VAR kn: Knode; h: INTEGER;
BEGIN
  IF ktable = NIL THEN NEW(ktable, Kprime) END;
  h := Khash(c, cf, d, df);
  NEW(kn); kn.c := c; kn.cf := cf; kn.d := d; kn.df := df; kn.n := n;
  kn.zapped := FALSE; kn.next := ktable[h]; ktable[h] := kn
END Kadd;

(* klook's search: TRUE, with its kerning in n, if c on cf then d on df
   is a pair of .kernpair's and not undone since *)
PROCEDURE Klook*(c, cf, d, df: INTEGER; VAR n: INTEGER): BOOLEAN;
VAR kp: Knode;
BEGIN
  IF ktable = NIL THEN RETURN FALSE END;
  kp := ktable[Khash(c, cf, d, df)];
  WHILE (kp # NIL) & ~((kp.c = c) & (kp.cf = cf) & (kp.d = d) & (kp.df = df)) DO
    kp := kp.next
  END;
  IF (kp # NIL) & ~kp.zapped THEN n := kp.n; RETURN TRUE END;
  RETURN FALSE
END Klook;

(* kzap: .kernpair's pairs with a character on f undone, as a font is
   mounted there *)
PROCEDURE Kzap(f: INTEGER);
VAR kp: Knode; i: INTEGER;
BEGIN
  IF ktable = NIL THEN RETURN END;
  FOR i := 0 TO Kprime - 1 DO
    kp := ktable[i];
    WHILE kp # NIL DO
      IF (kp.cf = f) OR (kp.df = f) THEN kp.zapped := TRUE END;
      kp := kp.next
    END
  END
END Kzap;

(* The entry for code c of a table of .lhang, .rhang, .kernafter or
   .kernbefore: 0 if there is none *)
PROCEDURE Single*(t: Ints; c: INTEGER): INTEGER;
BEGIN
  IF (t # NIL) & (c >= 0) & (c < LEN(t^)) THEN RETURN t[c] END;
  RETURN 0
END Single;

(* t's entry for code c set to n, t made, or grown, to hold it *)
PROCEDURE SetSingle*(VAR t: Ints; c, n: INTEGER);
VAR m: INTEGER;
BEGIN
  IF c < 0 THEN RETURN END;
  IF t = NIL THEN
    m := nchars;
    IF m <= c THEN m := c + 1 END;
    t := NewInts(m, 0)
  ELSIF c >= LEN(t^) THEN t := GrowInts(t, c + 1, FALSE)
  END;
  t[c] := n
END SetSingle;

(* What setfp and loadafm reset of the position nf *)
PROCEDURE Reset(nf: INTEGER);
VAR p: Pos;
BEGIN
  p := pos[nf];
  p.bd := 0; p.cs := 0; p.ccs := 0; p.zoom := 0; p.fallback := NIL;
  p.track.s1 := 0; p.track.n1 := 0; p.track.s2 := 0; p.track.n2 := 0;
  p.ftr := Identity();
  (* .kernafter's and .kernbefore's stay, as in the C *)
  p.lhang := NIL; p.rhang := NIL;
  Kzap(nf)
END Reset;

(* makefont: puts d's tables, nw entries of each, at nf; d NIL for
   tables of zeros *)
PROCEDURE MakeFont(nf: INTEGER; d: RoffDev.Font; nw: INTEGER);
VAR p: Pos; i: INTEGER;

  PROCEDURE At(t: Ints; i: INTEGER): INTEGER;
  BEGIN
    IF (t # NIL) & (i < LEN(t^)) THEN RETURN t[i] MOD 100H END;
    RETURN 0
  END At;

BEGIN
  p := pos[nf];
  p.width := NewInts(nw, 0); p.kern := NewInts(nw, 0);
  p.code := NewInts(nw, 0); p.fitab := NewInts(nchars, 0);
  IF d # NIL THEN
    FOR i := 0 TO nw - 1 DO
      p.width[i] := At(d.width, i); p.kern[i] := At(d.kern, i);
      p.code[i] := At(d.code, i)
    END;
    FOR i := 0 TO 128 - 32 + nchtab - 1 DO p.fitab[i] := At(d.fitab, i) END
  END;
  IF nw > 0 THEN p.spacewidth := p.width[0] ELSE p.spacewidth := 0 END;
  p.cspacewidth := -1
END MakeFont;

(* The struct Font that readfont read, at nf *)
PROCEDURE SetBase(nf: INTEGER; d: RoffDev.Font);
VAR p: Pos;
BEGIN
  p := pos[nf];
  p.mounted := TRUE; p.nwfont := d.nwfont MOD 100H;
  p.special := d.special; p.ligatures := d.ligatures; p.kernfont := 0;
  p.afmpos := 0; p.afm := NIL; p.supply := NIL; p.read := NIL
END SetBase;

(* onefont: prefix/file, with ".type" after it unless type is NIL or
   file ends in it. As in the C, a file whose last characters differ
   from type's only in type's first counts as ending in it. *)
PROCEDURE OneFont(prefix, file: ARRAY OF CHAR; type: String): String;
VAR path: String; fp, tp: LONGINT; eq: BOOLEAN;
BEGIN
  path := S.Concat3(prefix, "/", file);
  IF type # NIL THEN
    fp := S.Length(file); tp := S.Length(type^);
    REPEAT
      eq := file[fp] = type[tp];
      DEC(fp); DEC(tp)
    UNTIL ~eq OR (tp < 0) OR (fp < 0);
    IF tp >= 0 THEN path := S.Concat3(path^, ".", type^) END
  END;
  RETURN path
END OneFont;

(* getfontpath: where file is, in $TROFFONTS's directories or the
   device's, with type as onefont adds it *)
PROCEDURE GetFontPath(file-: ARRAY OF CHAR; type: String): String;
VAR dirs, dir, path: String; i, j: LONGINT; c: CHAR;
BEGIN
  dirs := RoffArgs.Getenv("TROFFONTS");
  IF dirs # NIL THEN
    i := 0;
    REPEAT
      j := i;
      WHILE (dirs[j] # 0X) & (dirs[j] # ":") DO INC(j) END;
      c := dirs[j];
      dir := S.Sub(dirs^, i, j - i);
      path := OneFont(dir^, file, type);
      IF Exists(path^) THEN RETURN path END;
      i := j + 1
    UNTIL c = 0X
  END;
  dir := S.Concat3(fontdir^, "/dev", devname^);
  RETURN OneFont(dir^, file, type)
END GetFontPath;

(* checkenminus: a font of punctuation that isn't S1 has only one of
   \- and \(en, as PostScript's endash is both; .ftr makes the other
   it. The C tests ftrtab[f][c_minus-32], which, just made the
   identity, is not 0. *)
PROCEDURE CheckEnMinus*(f: INTEGER);
VAR p: Pos;

  PROCEDURE Set(i, c: INTEGER);
  BEGIN
    IF (i >= 0) & (i < LEN(p.ftr^)) THEN p.ftr[i] := c END
  END Set;

  PROCEDURE Ftr(i: INTEGER): INTEGER;
  BEGIN
    IF (i >= 0) & (i < LEN(p.ftr^)) THEN RETURN p.ftr[i] END;
    RETURN 0
  END Ftr;

BEGIN
  p := pos[f];
  IF p.afmpos - 1 < 0 THEN RETURN END;
  IF (cEndash = 0) OR (cMinus = 0) THEN SpecNames END;
  IF ODD(p.afm.spec DIV RoffAfm.Punct) & ~ODD(p.afm.spec DIV RoffAfm.S1) THEN
    IF (Fitab(f, cEndash - 32) = 0) & (Ftr(cMinus - 32) # 0) THEN
      Set(cEndash, cMinus)
    ELSIF (Fitab(f, cEndash - 32) # 0) & (Ftr(cMinus - 32) # 0) THEN
      Set(cMinus, cEndash)
    END
  END
END CheckEnMinus;

(* nextfp: the first position free, or 0 if there is none below 256 *)
PROCEDURE NextFp*(): INTEGER;
VAR i: INTEGER;
BEGIN
  i := 1;
  WHILE i <= nfonts DO
    IF ~pos[i].mounted THEN RETURN i END;
    INC(i)
  END;
  IF i <= 255 THEN RETURN i END;
  RETURN 0
END NextFp;

(* mapft: name as the device's FONTMAP maps it *)
PROCEDURE MapFt*(name: String): String;
VAR m: String;
BEGIN
  IF fontmap # NIL THEN
    m := RoffFontMap.Get(fontmap, name^);
    IF m # NIL THEN RETURN m END
  END;
  RETURN name
END MapFt;

(* The message s and then t *)
PROCEDURE Error2(s-, t-: ARRAY OF CHAR);
BEGIN
  Msg.Begin; RoffDiag.String(s); RoffDiag.String(t); Msg.End
END Error2;

(* loadafm: mounts the AFM, OpenType or TrueType font file (found as
   getfontpath finds it) as rq at nf, or at the next position free if
   nf < 0; supply, if not NIL, is the font file to supply with it, or
   its kind. 1 if mounted; 0 if the file can't be opened, reported if
   required; -1 if it can't be read. *)
PROCEDURE LoadAfm*(nf, rq: INTEGER; file-: ARRAY OF CHAR; supply: String;
    required: BOOLEAN; spec: INTEGER): INTEGER;
VAR path, buf, data: String; size: LONGINT; a: RoffAfm.Font; r, have: Read;
  np: RoffAfm.Name; p: Pos; i: INTEGER;
BEGIN
  IF zapwcache # NIL THEN zapwcache(FALSE) END;
  IF nf < 0 THEN nf := NextFp() END;
  path := GetFontPath(file, S.New("afm"));
  IF ~Exists(path^) THEN
    path := GetFontPath(file, S.New("otf"));
    IF ~Exists(path^) THEN path := GetFontPath(file, S.New("ttf")) END
  END;
  IF dev.allpunct & ~ODD(spec DIV RoffAfm.Punct) THEN INC(spec, RoffAfm.Punct) END;
  (* the first loaded of this path and spec: the last in reads *)
  have := NIL; r := reads;
  WHILE r # NIL DO
    IF (r.path^ = path^) & (r.spec = spec) THEN have := r END;
    r := r.next
  END;
  NEW(r); r.path := path; r.spec := spec;
  IF have # NIL THEN
    a := have.a; r.kernfont := have.kernfont
  ELSE
    IF ~Slurp(path^, buf, size) THEN
      IF required THEN Error2("Can't open ", path^) END;
      RETURN 0
    END;
    a := RoffAfm.New(path^, file, spec, dev, codes);
    (* troff's name for it, which an OpenType font with no PostScript
       name is named by (.feature's messages, x X SupplyFont). The C
       keeps rq's two bytes, its own name only if it has one or two
       letters. *)
    a.namefont := Name(rq);
    IF ~RoffAfm.Get(a, buf^, size) THEN RETURN -1 END;
    MoreChars(a.nchars + 32 + 1 + 128 - 32 + nchtab + 32 + nchtab + 128
      + codes.max + 1);
    r.kernfont := 0
  END;
  r.a := a; r.next := reads; reads := r;
  Grow(nf + 1);
  p := pos[nf];
  p.mounted := TRUE; p.label := rq; p.afmpos := nafm + 1; p.afm := a;
  p.read := r; p.kernfont := r.kernfont;
  p.nwfont := a.nwfont; p.special := FALSE; p.ligatures := a.ligatures;
  p.supply := NIL;
  np := RoffAfm.Find(a, "space");
  IF np # NIL THEN p.spacewidth := a.width[np.afpos]
  ELSE p.spacewidth := a.width[0]
  END;
  p.cspacewidth := -1;
  p.width := NewInts(a.nchars, 0); p.kern := NewInts(a.nchars, 0);
  p.code := NewInts(a.nchars, 0);
  FOR i := 0 TO a.nchars - 1 DO
    p.width[i] := a.width[i]; p.kern[i] := a.kern[i]; p.code[i] := a.code[i]
  END;
  p.fitab := NewInts(nchars, 0);
  FOR i := 0 TO a.fichars - 1 DO
    IF i < nchars THEN p.fitab[i] := RoffAfm.Fitab(a, i) END
  END;
  IF setlig # NIL THEN setlig(nf) END;
  Reset(nf);
  INC(nafm);
  IF nf > nfonts THEN nfonts := nf END;
  IF supply # NIL THEN
    IF (supply^ = "pfb") OR (supply^ = "pfa") OR (supply^ = "t42")
        OR (supply^ = "otf") OR (supply^ = "ttf") THEN
      data := GetFontPath(file, supply)
    ELSE
      data := GetFontPath(supply^, NIL)
    END;
    p.supply := RoffAfm.EncodePath(data^);
    IF (I.realpage # NIL) & (I.realpage() # 0) & (suppliedHook # NIL) THEN
      suppliedHook(a.fontname, p.supply)
    END
  END;
  CheckEnMinus(nf);
  IF (I.realpage # NIL) & (I.realpage() # 0) & (mountedHook # NIL) THEN
    mountedHook(nf, Name(p.label), a.path, a.spec)
  END;
  RETURN 1
END LoadAfm;

(* .fkern's: the kerning less than k is none on f (-1: no kerning) *)
PROCEDURE SetKernFont*(f, k: INTEGER);
BEGIN
  pos[f].kernfont := k;
  IF pos[f].read # NIL THEN pos[f].read.kernfont := k END
END SetKernFont;

(* The place of ".afm" in s, or -1 *)
PROCEDURE AfmAt(s-: ARRAY OF CHAR): LONGINT;
VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i + 3 < LEN(s)) & (s[i] # 0X) DO
    IF (s[i] = ".") & (s[i + 1] = "a") & (s[i + 2] = "f") & (s[i + 3] = "m") THEN
      RETURN i
    END;
    INC(i)
  END;
  RETURN -1
END AfmAt;

(* The position at, mounted with name, a font file of the device's:
   either its tables (makefont), or the AFM file it names. f is its
   name as a request's, and the label is f, or f's first character for
   a file "X.afm"; the label given. *)
PROCEDURE MountDevFont(at, f: INTEGER; d: RoffDev.Font): INTEGER;
VAR ap: LONGINT; r: INTEGER; base: String;
BEGIN
  SetBase(at, d);
  ap := AfmAt(d.name^);
  IF ap >= 0 THEN
    IF ap = 1 THEN f := f MOD 100H END;
    base := S.Sub(d.name^, 0, ap);
    r := LoadAfm(at, f, base^, NIL, TRUE, 0);
    (* the C left fontbase[at] the struct Font it freed, and the tables
       those of the font there before; here, those tables, or a space
       alone if there were none (decision 11) *)
    IF (r # 1) & (pos[at].width = NIL) THEN MakeFont(at, NIL, 1) END
  ELSE
    MakeFont(at, d, d.nwfont MOD 100H);
    IF setlig # NIL THEN setlig(at) END
  END;
  RETURN f
END MountDevFont;

(* setfp: mounts the font f (named truename, if not NIL) at at, as the
   device's font file of that name says; at, or -1 if there is no such
   file. At 0, the font is used once: a FontPos is read next. *)
PROCEDURE SetFp*(at, f: INTEGER; truename: String): INTEGER;
VAR shortname, dir, path: String; d: RoffDev.Font;
BEGIN
  IF zapwcache # NIL THEN zapwcache(FALSE) END;
  IF truename # NIL THEN shortname := truename ELSE shortname := Name(f) END;
  shortname := MapFt(shortname);
  dir := S.Concat3(fontdir^, "/dev", devname^);
  path := S.Concat3(dir^, "/", shortname^);
  d := RoffDev.ReadFont(path^, dev, Msg.Warns(Msg.WarnFont));
  IF d = NIL THEN RETURN -1 END;
  Grow(at + 1);
  IF at > nfonts THEN nfonts := at END;
  f := MountDevFont(at, f, d);
  IF at = smnt THEN smnt := 0; sbold := 0 END;
  pos[at].label := f;
  IF f = ORD("S") THEN smnt := at END;
  Reset(at);
  IF (AfmAt(d.name^) < 0) & (I.realpage # NIL) & (I.realpage() # 0)
      & (mountedHook # NIL) THEN
    mountedHook(at, shortname, NIL, 0)
  END;
  IF at = 0 THEN I.ch := C.FontPos + ASH(LONG(f), 22) END;
  RETURN at
END SetFp;

(* findft: the position of the font i, a request's name or a number,
   mounting it at the next position past nfonts if it is not mounted;
   -1 if it can't be. As in the C, a digit is a position only below the
   special font's, and required has no effect. *)
PROCEDURE FindFt*(i: INTEGER; required: BOOLEAN): INTEGER;
VAR k, nk: INTEGER; mn: String; mp: LONGINT;
BEGIN
  k := i - ORD("0");
  IF (k >= 0) & (k <= nfonts) & (k < smnt) & pos[k].mounted THEN RETURN k END;
  k := 0;
  WHILE (k <= nfonts) & (pos[k].label # i) DO INC(k) END;
  IF k > nfonts THEN
    mn := Name(i); nk := k; mp := 0;
    k := S.Strtol(mn^, mp);
    IF (k >= 0) & (mp > 0) & (mn[mp] = 0X) & (k <= nfonts) & pos[k].mounted THEN
      RETURN k
    END;
    IF SetFp(nk, i, NIL) = -1 THEN RETURN -1 END;
    pos[nk].label := i;
    RETURN nk
  END;
  RETURN k
END FindFt;

(* The font i is mounted, or its font file could be: .if F's test. The
   C's findft mounted it to find out, at the next position, writing
   "Can't load font" for one not there; groff only answers, and so does
   this, writing nothing and mounting nothing (PLAN.md, Phase 7.5,
   chunk 1, #2b). *)
PROCEDURE Known*(i: INTEGER): BOOLEAN;
VAR k: INTEGER; mn, dir, path: String; mp: LONGINT;
BEGIN
  k := i - ORD("0");
  IF (k >= 0) & (k <= nfonts) & (k < smnt) & pos[k].mounted THEN RETURN TRUE END;
  k := 0;
  WHILE (k <= nfonts) & (pos[k].label # i) DO INC(k) END;
  IF k <= nfonts THEN RETURN TRUE END;
  mn := Name(i); mp := 0;
  k := S.Strtol(mn^, mp);
  IF (k >= 0) & (mp > 0) & (mn[mp] = 0X) & (k <= nfonts) & pos[k].mounted THEN
    RETURN TRUE
  END;
  mn := MapFt(mn);
  dir := S.Concat3(fontdir^, "/dev", devname^);
  path := S.Concat3(dir^, "/", mn^);
  RETURN RoffDev.ReadFont(path^, dev, FALSE) # NIL
END Known;

(* "fp: bad font position %d" *)
PROCEDURE BadPos(i: INTEGER);
BEGIN
  Msg.Begin; RoffDiag.String("fp: bad font position "); RoffDiag.Int(i);
  Msg.End
END BadPos;

(* casefp: .fp n F [file [supply]], with spec the special sets of .fps *)
PROCEDURE CaseFp*(spec: INTEGER);
VAR i, j, r: INTEGER; file, supply: String;
BEGIN
  INC(I.lgf);
  IF I.Skip(FALSE) THEN END;
  IF I.xflag # 0 THEN i := N.Hatoi() ELSE i := C.Cbits(I.Getch()) - ORD("0") END;
  IF (i < 0) OR (i > 255) THEN BadPos(i)
  ELSIF I.Skip(FALSE) THEN Msg.Error("fp: no font name")
  ELSE
    j := I.Getrq({0, 1});
    IF j = 0 THEN Msg.Error("fp: no font name")
    ELSIF I.Skip(FALSE) OR (I.Getname() = 0X) THEN
      IF i = 0 THEN BadPos(i) ELSE r := SetFp(i, j, NIL) END
    ELSE
      file := S.New(I.nextf^);
      IF ~I.Skip(FALSE) & (I.Getname() # 0X) THEN supply := S.New(I.nextf^)
      ELSE supply := NIL
      END;
      IF i = 0 THEN r := LoadAfm(-1, j, file^, supply, FALSE, spec)
      ELSE r := LoadAfm(i, j, file^, supply, FALSE, spec)
      END;
      IF r = 0 THEN
        IF i = 0 THEN
          IF Msg.Warns(Msg.WarnFont) THEN Error2("fp: cannot mount ", file^) END
        ELSE
          r := SetFp(i, j, file)
        END
      END
    END
  END
END CaseFp;

(* .fp *)
PROCEDURE CaseFp0*;
BEGIN
  CaseFp(0)
END CaseFp0;

(* casefps: .fps sets n F ..., sets the special sets, joined by : or , *)
PROCEDURE CaseFps*;
CONST NC = 1024;
VAR name: ARRAY NC OF CHAR; c, i, s, t: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  s := 0;
  REPEAT
    i := 0;
    LOOP
      IF i >= NC - 2 THEN EXIT END;
      c := I.Getach();
      IF (c = 0) OR (c = ORD(":")) OR (c = ORD(",")) THEN EXIT END;
      name[i] := CHR(c MOD 100H); INC(i)
    END;
    name[i] := 0X;
    IF name = "math" THEN t := RoffAfm.Math
    ELSIF name = "greek" THEN t := RoffAfm.Greek
    ELSIF name = "punct" THEN t := RoffAfm.Punct
    ELSIF name = "large" THEN t := RoffAfm.Large
    ELSIF name = "S1" THEN t := RoffAfm.S1
    ELSIF name = "S" THEN t := RoffAfm.S
    ELSE t := 0; Error2("fps: unknown special set ", name)
    END;
    IF ~ODD(s DIV t) THEN INC(s, t) END
  UNTIL c = 0;
  CaseFp(s)
END CaseFps;

(* ptinit's fonts: reads the device devname's DESC and FONTMAP in
   fontdir, and mounts its fonts; FALSE, reported, if DESC can't be
   read *)
PROCEDURE Init*(dir, name: String): BOOLEAN;
VAR i, label: INTEGER; d: RoffDev.Font; path, file: String;
BEGIN
  fontdir := dir; devname := name;
  nchars := FirstNChars;
  trtab := NewInts(nchars, 0); trnttab := NewInts(nchars, 0);
  trintab := NewInts(nchars, 0);
  FOR i := 0 TO nchars - 1 DO trtab[i] := i; trnttab[i] := i END;
  (* init1 *)
  trtab[C.Unpad] := ORD(" "); trtab[C.Stretch] := ORD(" ");
  trnttab[C.Unpad] := ORD(" "); trnttab[C.Stretch] := ORD(" ");
  codes := RoffAfm.NewCodes(); reads := NIL; nafm := 0; ktable := NIL;
  smnt := 0; sbold := 0; nfonts := 0; pos := NIL;
  Grow(NFont + 1);
  RoffDev.report := Report; RoffAfm.report := Report;
  path := S.Concat3(fontdir^, "/dev", devname^);
  file := S.Concat(path^, "/FONTMAP");
  IF ~RoffFontMap.Read(file^, fontmap) THEN
    I.Exit(1); RETURN FALSE
  END;
  file := S.Concat(path^, "/DESC");
  dev := RoffDev.ReadDesc(file^);
  IF dev = NIL THEN I.Exit(1); RETURN FALSE END;
  inch := dev.res; N.inch := inch; N.hor := dev.hor; N.vert := dev.vert;
  unitwidth := dev.unitwidth;
  IF dev.nfonts > 0 THEN nfonts := dev.nfonts ELSE nfonts := 0 END;
  nchtab := dev.nnames + 1;
  IF nchtab >= nchars - 128 THEN
    Error2("too many special characters in file ", file^);
    I.Exit(1); RETURN FALSE
  END;
  pstab := NewInts(dev.nsizes + 1, 0);
  FOR i := 0 TO dev.nsizes - 1 DO
    pstab[i] := SHORT(LONG(dev.sizes[i]) * inch DIV 72)
  END;
  SpecNames;
  Grow(nfonts + 1);
  (* ptinit's initbdtab: -u's emboldening of position 3, which the
     mounting below sets to 0 again, as in the C *)
  pos[3].bd := initbd;
  FOR i := 1 TO nfonts DO
    d := dev.fonts[i - 1];
    label := ORD(d.name[0]);
    IF label # 0 THEN label := C.Pair(label, ORD(d.name[1])) END;
    IF (smnt = 0) & d.special THEN smnt := i END;
    pos[i].label := MountDevFont(i, label, d)
  END;
  (* position 0, for fonts used once: a struct Font of zeros with room
     for EXTRAFONT less the rest; nwfont a char *)
  pos[0].mounted := TRUE; pos[0].label := 0;
  pos[0].nwfont := (ExtraFont - nchtab - (128 - 32) - FontSize) MOD 100H;
  MakeFont(0, NIL, pos[0].nwfont);
  RETURN TRUE
END Init;

BEGIN
  pos := NIL; nfonts := 0; smnt := 0; sbold := 0; dev := NIL;
  fontdir := NIL; devname := NIL; fontmap := NIL; pstab := NIL;
  nchtab := 0; inch := 72000; unitwidth := 1; nchars := 0;
  trtab := NIL; trnttab := NIL; trintab := NIL; codes := NIL; reads := NIL; nafm := 0;
  mountedHook := NIL; suppliedHook := NIL; zapwcache := NIL; setlig := NIL;
  initbd := 0
END TroffFonts.
