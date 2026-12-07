MODULE dpost;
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
 * Copyright 1994 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*
 * Copyright 2002 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "dpost.c	1.11	05/06/08 SMI"	 SVr4.0 1.2		*)
(*	from OpenSolaris "misc.c	1.6	05/06/08 SMI"	*)
(*	from OpenSolaris "glob.c	1.5	05/06/08 SMI"	 SVr4.0 1.1		*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)dpost.c	1.176 (gritter) 8/19/08
 * Sccsid @(#)misc.c	1.14 (gritter) 12/25/06
 *)

(* dpost: troff's device-independent output, ditroff, as PostScript.
   From heirloom-doctools' troff/troff.d/dpost.d: dpost.c (main,
   options, setpaths, setmarks, setup, arguments, done, account, conv,
   devcntrl, fontinit, reset, t_init, t_page, t_trailer, redirect,
   header), misc.c (error, out_list, in_olist, str_convert) and glob.c;
   CDDL, as they are. RoffDitroff reads the commands; this acts on them.

   The pages are written to one stream, and the global data, resources,
   supplied and needed resources and custom page setup to five others,
   kept in memory (DpostOut); at the end the header goes to standard
   output, and each stream after it in its place. So a fatal error
   before the end leaves standard output empty, as the C's temporary
   files leave it; one in the header leaves the header's start, as the
   C's exit flushes it.

   Phase 6.2, chunk 1, has the options, the streams, the header and
   setup, pages and -o, -R, x X PS and PSSetup, the trailer, errors and
   the exit status. Chunk 2 adds, from dpost.c, t_sf, setfont, t_font,
   t_size, setsize, t_charht, t_slant, xymove, put1s, put1, oput,
   starttext, endtext, endstring, endline, addchar, addoctal, t_track,
   t_strack, needresource, documentfont and documentfonts: the fonts
   of DESC and their text in encoding 0, the motions, x Height,
   x Slant, Track, HorScale and Sync, %%DocumentFonts and the needed
   resources; the fonts' positions are DpostFont's. The AFM fonts and
   the other encodings, charlib (chunk 3), SupplyFont (4), drawing,
   color and the other x X commands (Phase 6.3) are read and, for now,
   passed over.

   Differences from the C (docs/user/differences.md; PLAN.md, Phase
   6.2):
   - %%Creator and the pdfmark's /Creator name poroff's dpost (choice
     2b).
   - The pdfmark's /CreationDate has the zone's offset in force, its
     minutes never negative; SOURCE_DATE_EPOCH, if set, gives the
     date, in UTC, and a bad one is a fatal error in grops' words
     (choice 3c).
   - Under decision 11: -o takes any number of ranges, where the C
     writes past its list after 255; a file that can't be opened is
     passed over with -I, which the C reads through a null pointer; and
     a DESC that can't be read stops dpost even with -I, where the C
     copies the device from a null pointer; with -I, an illegal font
     keeps the font that was set, where the C reads the tables of font
     -1; before x init, s and x H are passed over and f is a font not
     mounted, where the C reads tables it hasn't made; and the code of
     a character is checked against its font's tables.
   - With -I, an unknown character is passed over after its message,
     where the C writes the trailer there and goes on (#2b).
   - As RoffDitroff reads them (Phase 6.1), a number that isn't there
     is an error, and lines are counted as they are. *)

IMPORT UnixErrors, UnixFiles, RoffArgs, RoffData, RoffDev, RoffDiag,
  RoffFontMap, RoffInput, RoffOut, D := RoffDitroff, Getopt := RoffGetopt,
  Reals := RoffReals, Date := DpostDate, F := DpostFont, Out := DpostOut,
  Request := DpostRequest, S := RoffStrings;

CONST
  Creator = "poroff dpost (from Heirloom Documentation Tools dpost 8.77)";
  OptNames = "a:c:e:m:n:o:p:tw:x:y:A:C:J:F:H:L:M:OP:R:S:T:DI";
  MaxEncoding = 5;
  Slop = 0.2;  (* the horizontal error accepted, in points *)
  Points = 72.3D0;
  FractSize = D.FractSize;
  MaxInternal = 1536;  (* the most internal font number seenfonts[] has *)
  MaxStack = 50;  (* the most strings to a "t" *)
  DevSize = 20;  (* devname[], with its 0X *)

  (* -M's marks: Mflag *)
  Cut = 0; Star = 1; Reg = 2; Col = 3;

TYPE
  Pairs = POINTER TO ARRAY OF INTEGER;

  (* the fonts in %%DocumentFonts *)
  Names = POINTER TO NameDesc;
  NameDesc = RECORD
    name: S.String;
    next: Names
  END;

VAR
  (* the streams: the pages (the C's stdout), the global data, the
     resources, the supplied and needed resources, the custom page setup;
     tf, the page's, is body or null *)
  body, gf, rf, sf, nf, pf, tf, null: Out.Stream;

  prologue, colorfile, drawfile, cutmarksfile, formfile, baselinefile,
    fontdir, hostfontdir, realdev, devname: S.String;
  realIsDev: BOOLEAN;  (* realdev is devname, as the C's pointer to it *)

  formsperpage, copies, encoding, realencoding, languageLevel, binary,
    res, printed, lastpg, slop, rvslop: INTEGER;
  pointslop, widthfac: REAL;
  eflag, sflag, ignore, picflag, initialized, seenpage: BOOLEAN;
  marks: SET;
  lineno: LONGINT;
  acct: LONGINT;  (* the accounting file, or -1 *)

  (* -o's ranges, olist[0 .. nolist-1], first and last of each *)
  olist: Pairs;
  nolist: INTEGER;

  (* the font and size set; DESC's sizes, pstab[0 .. nsizes-1] *)
  font, subfont, size, nsizes, unitwidth: INTEGER;
  fractsize, horscale: REAL;
  pstab: RoffDev.Ints;

  (* where the next text goes, and what the printer has: reset *)
  hpos, vpos, lasty, savey, lastfont, lastsubfont, lastsize: INTEGER;
  lastx, lastw, lastfractsize, lasthorscale: REAL;

  (* the strings of text being written *)
  textcount, charcount, stringstart, laststrstart, lastend, wordspace: INTEGER;
  lastAdded: CHAR;  (* addchar's lastc *)
  put1sIndex: INTEGER;  (* put1s's i *)

  (* x X Track's: tracked is 1 if the printer has it, -1 if it is to be
     written *)
  track, lasttrack, tracked: INTEGER;

  (* %%DocumentFonts, in df, and %%DocumentNeededResources *)
  seenfonts: ARRAY MaxInternal + 1 OF BOOLEAN;
  df: Out.Stream;
  docfonts, docpos, nfcount: INTEGER;
  docnames: Names;

(* Ends a message begun with RoffDiag.Begin, as error() does: the line
   and the page, if there are any; then stops, if fatal, unless -I *)
PROCEDURE Fail(fatal: BOOLEAN);
BEGIN
  IF lineno > 0 THEN
    RoffDiag.String(" (line "); RoffDiag.Int(lineno); RoffDiag.Char(")")
  END;
  IF printed > 0 THEN
    RoffDiag.String(" (page "); RoffDiag.Int(printed); RoffDiag.Char(")")
  END;
  RoffDiag.Ln; RoffDiag.End;
  IF fatal & ~ignore THEN RoffDiag.Exit(1) END
END Fail;

(* A fatal error, msg and then arg *)
PROCEDURE Fatal(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg); RoffDiag.String(arg); Fail(TRUE)
END Fatal;

(* The int that a double x becomes in C, for the x dpost has *)
PROCEDURE Trunc(x: LONGREAL): INTEGER;
BEGIN
  IF x >= MAX(INTEGER) THEN RETURN MAX(INTEGER)
  ELSIF x <= MIN(INTEGER) THEN RETURN MIN(INTEGER)
  ELSIF x >= 0 THEN RETURN SHORT(ENTIER(x))
  ELSE RETURN -SHORT(ENTIER(-x))
  END
END Trunc;

(* atof's value of s, for -S: blanks, a sign, digits with a point, and
   an exponent; 0 if there is no number. The C library's hexadecimal
   numbers, infinities and NaNs are not read. *)
PROCEDURE Atof(s-: ARRAY OF CHAR): LONGREAL;
  VAR i: LONGINT; x, scale: LONGREAL; neg, eneg, digits: BOOLEAN;
    e, j: INTEGER;
BEGIN
  i := 0; x := 0; digits := FALSE;
  WHILE S.IsSpace(s[i]) DO INC(i) END;
  neg := s[i] = "-";
  IF (s[i] = "-") OR (s[i] = "+") THEN INC(i) END;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO
    x := x * 10 + (ORD(s[i]) - ORD("0")); INC(i); digits := TRUE
  END;
  IF s[i] = "." THEN
    INC(i); scale := 1;
    WHILE (s[i] >= "0") & (s[i] <= "9") DO
      scale := scale / 10; x := x + (ORD(s[i]) - ORD("0")) * scale;
      INC(i); digits := TRUE
    END
  END;
  IF digits & ((s[i] = "e") OR (s[i] = "E")) THEN
    j := 1; eneg := FALSE;
    IF (s[i + 1] = "-") OR (s[i + 1] = "+") THEN
      eneg := s[i + 1] = "-"; j := 2
    END;
    IF (s[i + j] >= "0") & (s[i + j] <= "9") THEN
      i := i + j; e := 0;
      WHILE (s[i] >= "0") & (s[i] <= "9") DO
        IF e < 1000 THEN e := e * 10 + ORD(s[i]) - ORD("0") END;
        INC(i)
      END;
      WHILE e > 0 DO
        IF eneg THEN x := x / 10 ELSE x := x * 10 END;
        DEC(e)
      END
    END
  END;
  IF neg THEN x := -x END;
  RETURN x
END Atof;

(* Whether s begins with word: global.h's prefix(s, word) *)
PROCEDURE Prefix(s-, word-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (word[i] # 0X) & (s[i] = word[i]) DO INC(i) END;
  RETURN word[i] = 0X
END Prefix;

(* The device, which is the C's devname if realdev points to it *)
PROCEDURE RealDev(): S.String;
BEGIN
  IF realIsDev THEN RETURN devname ELSE RETURN realdev END
END RealDev;

(* s, cut to fit devname[] *)
PROCEDURE DevName(s-: ARRAY OF CHAR): S.String;
BEGIN
  IF S.Length(s) >= DevSize THEN RETURN S.Sub(s, 0, DevSize - 1)
  ELSE RETURN S.New(s)
  END
END DevName;

(* -o's ranges *)

(* The number at s[i], read on past it, or err if s[i] isn't a digit:
   str_convert. It wraps as the C's int does. *)
PROCEDURE StrConvert(s-: ARRAY OF CHAR; VAR i: LONGINT; err: INTEGER): INTEGER;
  VAR v: HUGEINT;
BEGIN
  IF (s[i] < "0") OR (s[i] > "9") THEN RETURN err END;
  v := 0;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO
    v := (v * 10 + ORD(s[i]) - ORD("0")) MOD 100000000H;
    INC(i)
  END;
  IF v >= 80000000H THEN v := v - 100000000H END;
  RETURN SHORT(v)
END StrConvert;

PROCEDURE AddRange(start, stop: INTEGER);
  VAR b: Pairs; k: INTEGER;
BEGIN
  IF nolist + 2 > LEN(olist^) THEN
    NEW(b, 2 * LEN(olist^));
    FOR k := 0 TO nolist - 1 DO b[k] := olist[k] END;
    olist := b
  END;
  olist[nolist] := start; olist[nolist + 1] := stop; INC(nolist, 2)
END AddRange;

(* -o's list of pages, "1,3-5,7-": out_list *)
PROCEDURE OutList(s-: ARRAY OF CHAR);
  VAR i: LONGINT; start, stop: INTEGER;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    start := StrConvert(s, i, 0); stop := start;
    IF s[i] = "-" THEN INC(i); stop := StrConvert(s, i, 9999) END;
    IF start > stop THEN
      RoffDiag.Begin; RoffDiag.String("illegal range ");
      RoffDiag.Int(start); RoffDiag.Char("-"); RoffDiag.Int(stop);
      Fail(TRUE)
    END;
    AddRange(start, stop);
    IF s[i] # 0X THEN INC(i) END
  END
END OutList;

(* Whether page n is to be written: in_olist; every page, with no -o *)
PROCEDURE InOlist(n: INTEGER): BOOLEAN;
  VAR i: INTEGER;
BEGIN
  IF nolist = 0 THEN RETURN TRUE END;
  i := 0;
  WHILE i < nolist DO
    IF (n >= olist[i]) & (n <= olist[i + 1]) THEN RETURN TRUE END;
    INC(i, 2)
  END;
  RETURN FALSE
END InOlist;

(* The page's output goes to the pages if page pg is written, else
   nowhere: redirect *)
PROCEDURE Redirect(pg: INTEGER);
BEGIN
  IF (pg >= 0) & InOlist(pg) THEN tf := body ELSE tf := null END
END Redirect;

(* The printer's position, font and size are to be set again before the
   next text: reset *)
PROCEDURE Reset;
BEGIN
  lastx := -(slop + 1);
  lasty := -1; savey := -1;
  lastfont := -1; lastsubfont := -1; lastsize := -1;
  IF tracked # 0 THEN tracked := -1 END
END Reset;

(* Writes n to tf as %d, and gives the bytes written *)
PROCEDURE IntCount(n: INTEGER): INTEGER;
  VAR k: INTEGER; m: HUGEINT;
BEGIN
  Out.Int(tf, n);
  k := 1; m := n;
  IF m < 0 THEN INC(k); m := -m END;
  WHILE m >= 10 DO INC(k); m := m DIV 10 END;
  RETURN k
END IntCount;

(* Writes x to s as %g *)
PROCEDURE G(s: Out.Stream; x: LONGREAL);
  VAR t: ARRAY 32 OF CHAR;
BEGIN
  Reals.G(x, t); Out.String(s, t)
END G;

(* The text: encoding 0's; the others are chunk 3's *)

(* Begins a string, if none is begun: starttext *)
PROCEDURE StartText;
BEGIN
  IF textcount < 1 THEN
    IF encoding = 0 THEN Out.Char(tf, "("); charcount := 1 END;
    textcount := 1;
    stringstart := hpos; lastx := hpos;
    laststrstart := MIN(INTEGER)
  END
END StartText;

(* Writes the strings begun, if any: endtext *)
PROCEDURE EndText;
BEGIN
  IF textcount > 0 THEN
    IF encoding = 0 THEN
      Out.Char(tf, ")"); Out.Int(tf, stringstart); Out.String(tf, " t");
      Out.Ln(tf)
    END;
    charcount := 0
  END;
  textcount := 0
END EndText;

(* Ends a string, and begins another where the text is now: endstring *)
PROCEDURE EndString;
BEGIN
  IF encoding = 0 THEN
    Out.Char(tf, ")"); INC(charcount, 1 + IntCount(stringstart));
    IF charcount >= 60 THEN Out.Ln(tf); charcount := 0 END;
    Out.Char(tf, "("); INC(charcount);
    INC(textcount);
    stringstart := hpos; lastx := hpos
  END
END EndString;

(* Moves to the text's line: endline *)
PROCEDURE EndLine;
BEGIN
  EndText;
  IF encoding = 0 THEN
    Out.Int(tf, hpos); Out.Char(tf, " "); Out.Int(tf, vpos);
    Out.String(tf, " m"); Out.Ln(tf);
    savey := vpos
  END;
  lastx := hpos; stringstart := hpos; lastend := hpos;
  lasty := vpos
END EndLine;

(* Tracking *)

(* x X Track's amount, from the text after it: t_track *)
PROCEDURE TTrack(text-: ARRAY OF CHAR);
  VAR t: INTEGER; i: LONGINT;
BEGIN
  (* sscanf's "%d": no number gives 0 *)
  i := 0; t := S.Strtol(text, i);
  IF t # lasttrack THEN tracked := -1
  ELSIF (t # 0) & (tracked # -1) THEN tracked := 1
  END;
  track := t
END TTrack;

(* Writes the tracking: t_strack *)
PROCEDURE TStrack;
BEGIN
  EndText;
  Out.Int(tf, track); Out.String(tf, " T"); Out.Ln(tf);
  IF tf = body THEN
    IF track # 0 THEN tracked := 1 ELSE tracked := 0 END;
    lasttrack := track
  END
END TStrack;

(* The document's fonts and needed resources *)

(* A %%DocumentNeededResources line: needresource *)
PROCEDURE NeedResource(what-, name-: ARRAY OF CHAR);
BEGIN
  IF nfcount = 0 THEN Out.String(nf, "%%DocumentNeededResources: ")
  ELSE Out.String(nf, "%%+ ")
  END;
  INC(nfcount);
  Out.String(nf, what); Out.String(nf, name); Out.Ln(nf)
END NeedResource;

(* The font name, the first time it is used: in %%DocumentFonts, its
   lines kept under 80 bytes, and in %%DocumentNeededResources (t_dosupply,
   which SupplyFont, chunk 4, will change): documentfont *)
PROCEDURE DocumentFont(name: S.String);
  VAR p: Names;
BEGIN
  p := docnames;
  WHILE (p # NIL) & ~S.Equal(p.name^, name^) DO p := p.next END;
  IF p = NIL THEN
    NEW(p); p.name := name; p.next := docnames; docnames := p;
    IF docfonts = 0 THEN
      Out.String(df, "%%DocumentFonts:"); docpos := 16
    ELSIF docpos + S.Length(name^) >= 80 THEN
      Out.Ln(df); Out.String(df, "%%+"); docpos := 0
    END;
    INC(docfonts);
    Out.Char(df, " "); Out.String(df, name^);
    docpos := docpos + 1 + SHORT(S.Length(name^));
    NeedResource("font ", name^)
  END
END DocumentFont;

(* The font's PostScript name, from its .name file, the first time it is
   used: documentfonts *)
PROCEDURE DocumentFonts;
  VAR path, word, rd: S.String;
BEGIN
  rd := RealDev();
  path := S.Concat3(fontdir^, "/dev", rd^);
  path := S.Concat3(path^, "/", F.mounts[font].name^);
  path := S.Concat(path^, ".name");
  IF F.FirstWord(path^, word) THEN DocumentFont(word) END
END DocumentFonts;

(* Sets the font and size: t_sf. "f" sets both, "s" the size, "F" the
   font; "h" both, scaled. A forced flush sets both. *)
PROCEDURE TSf(forceflush: BOOLEAN);
  VAR fnum: INTEGER; cmd: CHAR; path: S.String; m: F.Mount;
BEGIN
  m := F.mounts[font];
  IF m.name = NIL THEN RETURN END;
  EndText;
  fnum := m.number;
  IF (fnum > MaxInternal) OR (fnum < 0) THEN fnum := 0 END;
  IF (fnum > 0) & ~seenfonts[fnum] & (hostfontdir # NIL) THEN
    path := S.Concat3(hostfontdir^, "/", m.name^);
    IF F.Readable(path^) & (tf = body) THEN  (* doglobal *)
      IF Out.CopyFile(path^, rf) THEN END;
      Reset
    END
  END;
  cmd := "f";
  IF ~forceflush THEN
    IF (font = lastfont) & (subfont = lastsubfont) THEN cmd := "s"
    ELSIF (size = lastsize) & (fractsize = lastfractsize) THEN cmd := "F"
    END
  END;
  IF horscale # 1 THEN cmd := "h" END;
  IF tf = body THEN
    lastfont := font; lastsubfont := subfont; lastsize := size;
    lastfractsize := fractsize; lasthorscale := horscale;
    IF ~seenfonts[fnum] THEN DocumentFonts END;
    (* the AFM font's encoding vector: chunk 3 *)
    seenfonts[fnum] := TRUE
  END;
  IF (cmd = "f") OR (cmd = "s") OR (cmd = "h") THEN
    IF size # FractSize THEN Out.Int(tf, pstab[size - 1]) ELSE G(tf, fractsize) END;
    Out.Char(tf, " ")
  END;
  (* an AFM font's "&name" and "@name": chunk 3 *)
  IF (cmd = "f") OR (cmd = "F") OR (cmd = "h") THEN
    Out.String(tf, m.name^); Out.Char(tf, " ")
  END;
  IF cmd = "h" THEN G(tf, horscale); Out.Char(tf, " ") END;
  Out.Char(tf, cmd); Out.Ln(tf);
  IF (m.height # 0) OR (m.slant # 0) THEN
    Out.Int(tf, m.slant); Out.Char(tf, " ");
    IF m.height # 0 THEN G(tf, m.height)
    ELSIF size # FractSize THEN G(tf, pstab[size - 1])
    ELSE G(tf, fractsize)
    END;
    Out.String(tf, " changefont"); Out.Ln(tf)
  END;
  IF (tracked < 0) OR (tracked > 0) & forceflush THEN TStrack END
END TSf;

(* Fonts and sizes *)

(* Font position n is used next: setfont *)
PROCEDURE SetFont(n: INTEGER);
BEGIN
  IF (n < 0) OR (n > F.NFont) THEN
    RoffDiag.Begin; RoffDiag.String("illegal font "); RoffDiag.Int(n);
    Fail(TRUE);
    RETURN  (* with -I: decision 11 *)
  END;
  IF (F.mounts[n].name = NIL) & (F.mounts[n].number = 0) THEN F.LoadDefault END;
  IF (F.mounts[n].name = NIL) & (F.mounts[n].number = 0) THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.Int(n);
    RoffDiag.String(" not loaded: check 'dpost' input for 'x font ");
    RoffDiag.Int(n); RoffDiag.String(" XXX' before 'f"); RoffDiag.Int(n);
    RoffDiag.Char("'"); Fail(TRUE)
  END;
  font := n; subfont := 0;
  horscale := 1; lasthorscale := 1
END SetFont;

(* f's position, with the special fonts loaded after the last, once a
   page has begun: t_font *)
PROCEDURE TFont(s-: ARRAY OF CHAR): INTEGER;
  VAR n: INTEGER;
BEGIN
  n := S.Atoi(s, 0);
  IF seenpage THEN
    IF (n < 0) OR (n > F.nfonts) THEN
      RoffDiag.Begin; RoffDiag.String("illegal font position "); RoffDiag.Int(n);
      Fail(TRUE)
    END;
    IF ~F.gotspecial OR ~F.gotregular THEN F.LoadSpecial END
  END;
  IF tracked # 0 THEN tracked := -1 END;
  track := 0;
  RETURN n
END TFont;

(* The size of n points, as DESC's size it is, or the next larger, from
   1: t_size *)
PROCEDURE TSize(n: INTEGER): INTEGER;
  VAR i: INTEGER;
BEGIN
  IF (pstab = NIL) OR (n <= pstab[0]) THEN RETURN 1  (* before x init: decision 11 *)
  ELSIF n >= pstab[nsizes - 1] THEN RETURN nsizes
  END;
  i := 0;
  WHILE n > pstab[i] DO INC(i) END;
  RETURN i + 1
END TSize;

(* setsize *)
PROCEDURE SetSize(n: INTEGER; f: REAL);
BEGIN
  size := n; fractsize := f;
  horscale := 1; lasthorscale := 1
END SetSize;

(* x Height: t_charht *)
PROCEDURE TCharht(n: INTEGER; f: REAL);
BEGIN
  IF n = FractSize THEN F.mounts[font].height := f
  ELSIF (size # FractSize) & (pstab # NIL) & (n = pstab[size - 1]) THEN
    (* the C compares n with pstab[-24] at a fractional size, and before
       x init through a null pointer: decision 11 *)
    F.mounts[font].height := 0
  ELSE F.mounts[font].height := n
  END;
  lastfont := -1; lastsubfont := -1
END TCharht;

(* x Slant: t_slant *)
PROCEDURE TSlant(n: INTEGER);
BEGIN
  F.mounts[font].slant := n;
  lastfont := -1; lastsubfont := -1
END TSlant;

(* Moves to (x, y), on the page: xymove *)
PROCEDURE XyMove(x, y: INTEGER);
BEGIN
  hpos := x; vpos := y;
  Out.Int(tf, hpos); Out.Char(tf, " "); Out.Int(tf, vpos);
  Out.String(tf, " m"); Out.Ln(tf);
  lastx := hpos; lasty := vpos; savey := vpos
END XyMove;

(* Characters *)

(* What is to be set before the next character: oprep; stext, before
   one in a string *)
PROCEDURE Oprep(stext: BOOLEAN);
BEGIN
  IF textcount > MaxStack THEN EndText END;
  IF (font # lastfont) OR (size # lastsize) OR (subfont # lastsubfont)
      OR (size = FractSize) & (fractsize # lastfractsize)
      OR (horscale # lasthorscale) THEN
    TSf(FALSE)
  END;
  IF tracked < 0 THEN TStrack END;
  IF vpos # lasty THEN EndLine END;
  IF stext THEN
    StartText;
    IF ABS(hpos - lastx) > slop THEN EndString END
  END;
  wordspace := 0
END Oprep;

(* Adds ch to the string: addchar *)
PROCEDURE AddChar(ch: CHAR);
BEGIN
  subfont := 0;
  IF lastAdded # "\" THEN Oprep(TRUE) END;
  lastAdded := ch;
  IF encoding = 0 THEN
    Out.Char(tf, ch);
    INC(charcount);
    IF (charcount > 72) & (ch # "\") THEN
      Out.Char(tf, "\"); Out.Ln(tf); charcount := 0
    END
  END
END AddChar;

(* Adds code c, not printable ASCII, to the string as an octal escape:
   addoctal *)
PROCEDURE AddOctal(c: INTEGER);
  VAR d: ARRAY 12 OF CHAR; k: INTEGER;
BEGIN
  Oprep(FALSE);
  subfont := 0;  (* an AFM font's encoding map: chunk 3 *)
  Oprep(TRUE);
  IF encoding = 0 THEN
    (* "\\%03o" *)
    k := 0;
    REPEAT d[k] := CHR(ORD("0") + c MOD 8); c := c DIV 8; INC(k) UNTIL c = 0;
    WHILE k < 3 DO d[k] := "0"; INC(k) END;
    Out.Char(tf, "\"); INC(charcount, k + 1);
    WHILE k > 0 DO DEC(k); Out.Char(tf, d[k]) END;
    IF charcount >= 72 THEN Out.Char(tf, "\"); Out.Ln(tf); charcount := 0 END
  END
END AddOctal;

(* Code c of the font: oput *)
PROCEDURE Oput(c: INTEGER);
BEGIN
  IF (c >= 32) & (c <= 126) THEN
    IF ((c = ORD("(")) OR (c = ORD(")")) OR (c = ORD("\"))) & (encoding # 5) THEN
      AddChar("\")
    END;
    AddChar(CHR(c))
  ELSIF c > 32 THEN AddOctal(c)
  ELSE  (* charlib: chunk 3 *)
  END;
  lastx := lastx + lastw
END Oput;

(* The index of character c - 32 in font position k's tables, or 0 *)
PROCEDURE Fit(k, c: INTEGER): INTEGER;
  VAR f: RoffDev.Font;
BEGIN
  f := F.mounts[k].font;
  IF (f = NIL) OR (f.fitab = NIL) OR (c >= LEN(f.fitab^)) THEN RETURN 0 END;
  RETURN f.fitab[c]
END Fit;

(* Character c: in the font set, or else in the first special font that
   has it, from smnt on; with its width: put1. As the C does, a
   character from a special font sets horscale back to 1. *)
PROCEDURE Put1(c: INTEGER);
  VAR i, j, k, ofont, code, n: INTEGER; f: RoffDev.Font; x: REAL;
BEGIN
  DEC(c, 32);
  IF c <= 0 THEN RETURN END;
  k := font; ofont := font;
  i := Fit(k, c);
  IF (i = 0) & (F.smnt > 0) THEN
    k := F.smnt; j := 0;
    WHILE j <= F.nfonts DO
      IF k # 0 THEN
        i := Fit(k, c);
        IF i # 0 THEN SetFont(k); j := F.nfonts END
      END;
      IF i = 0 THEN k := (k + 1) MOD (F.nfonts + 1) END;
      INC(j)
    END
  END;
  lastw := 0;
  IF i # 0 THEN
    f := F.mounts[k].font;
    IF (i < LEN(f.code^)) & (f.code[i] # 0) THEN
      code := f.code[i];
      x := horscale * widthfac;
      IF size # FractSize THEN
        n := (f.width[i] * pstab[size - 1] + unitwidth DIV 2) DIV unitwidth
      ELSE
        lastw := f.width[i] * fractsize; lastw := lastw + unitwidth DIV 2;
        lastw := lastw / unitwidth; n := Trunc(lastw)
      END;
      lastw := x * n;
      IF widthfac = 1 THEN lastw := Trunc(lastw) END;
      IF (track # 0) & (encoding # MaxEncoding + 2) THEN lastw := lastw + track END;
      (* an AFM font's character with no code: chunk 3 *)
      Oput(code)
    END
  END;
  IF font # ofont THEN SetFont(ofont) END
END Put1;

(* The character named s: put1s. The last found is tried first. *)
PROCEDURE Put1s(s-: ARRAY OF CHAR);
  VAR d: RoffDev.Device;
BEGIN
  (* a "PS" name in an AFM font: chunk 3 *)
  d := F.dev;
  IF d = NIL THEN RETURN END;  (* before x init: decision 11 *)
  IF (put1sIndex >= d.nnames) OR ~S.Equal(s, d.names[put1sIndex]^) THEN
    put1sIndex := 0;
    WHILE (put1sIndex < d.nnames) & ~S.Equal(d.names[put1sIndex]^, s) DO
      INC(put1sIndex)
    END
  END;
  IF put1sIndex < d.nnames THEN Put1(put1sIndex + 128) ELSE put1sIndex := 0 END
END Put1s;

(* Sets the color wanted, if any: setcolor. Color is Phase 6.3's. *)
PROCEDURE SetColor;
END SetColor;

(* The options *)

(* -L's "name:file", or "file", the prologue: setpaths. The name is
   ended by a run of ":" and " ", and need only begin with the file's
   name; one not known is passed over. *)
PROCEDURE SetPaths(name-: ARRAY OF CHAR);
  VAR i: LONGINT; path: S.String;
BEGIN
  i := 0;
  WHILE (name[i] # 0X) & (name[i] # ":") & (name[i] # " ") DO INC(i) END;
  WHILE (name[i] = ":") OR (name[i] = " ") DO INC(i) END;
  IF name[i] = 0X THEN i := 0 END;  (* no "name:" *)
  path := S.Sub(name, i, S.Length(name) - i);
  IF (i = 0) OR Prefix(name, "prologue") THEN prologue := path
  ELSIF Prefix(name, "draw") THEN drawfile := path
  ELSIF Prefix(name, "color") THEN colorfile := path
  ELSIF Prefix(name, "form") THEN formfile := path
  ELSIF Prefix(name, "baseline") THEN baselinefile := path
  ELSIF Prefix(name, "cutmarks") THEN cutmarksfile := path
  END
END SetPaths;

(* -M's marks, separated by ":", each a word or a word with more after
   it: setmarks *)
PROCEDURE SetMarks(s-: ARRAY OF CHAR);
  VAR i, j: LONGINT; w: S.String;
BEGIN
  i := 0;
  LOOP
    j := i;
    WHILE (s[j] # 0X) & (s[j] # ":") DO INC(j) END;
    w := S.Sub(s, i, j - i);
    IF Prefix(w^, "cutmarks") THEN INCL(marks, Cut)
    ELSIF Prefix(w^, "registrationmarks") THEN INCL(marks, Reg)
    ELSIF Prefix(w^, "startargets") THEN INCL(marks, Star)
    ELSIF Prefix(w^, "colorbars") THEN INCL(marks, Col)
    ELSIF Prefix(w^, "all") THEN marks := marks + {0 .. 5}
    ELSE Fatal("unknown mark: -M ", w^)
    END;
    IF s[j] = 0X THEN EXIT END;
    i := j + 1
  END
END SetMarks;

(* -A and -J: the accounting file, appended to *)
PROCEDURE OpenAccounting(path: S.String);
  VAR fd: LONGINT; err: UnixErrors.Error;
BEGIN
  IF UnixFiles.OpenWrite(path^, {UnixFiles.create, UnixFiles.append}, 1B6H,
      fd, err) THEN
    IF acct >= 0 THEN UnixFiles.Close(acct) END;
    acct := fd
  ELSE
    Fatal("can't open accounting file ", path^)
  END
END OpenAccounting;

(* The options, in order; what they write goes to the pages' stream,
   ahead of the setup: options. The operands are left in p. *)
PROCEDURE Options(p: Getopt.Parser);
  VAR ch: CHAR; arg: S.String;
BEGIN
  WHILE Getopt.Next(p, ch, arg) DO
    CASE ch OF
    | "a":
      Out.String(body, "/aspectratio "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "c":
      copies := S.Atoi(arg^, 0);
      Out.String(body, "/#copies "); Out.String(body, arg^);
      Out.String(body, " store"); Out.Ln(body)
    | "e":
      encoding := S.Atoi(arg^, 0);
      IF (encoding < 0) OR (encoding > MaxEncoding) THEN encoding := 0
      ELSE eflag := TRUE
      END;
      realencoding := encoding
    | "m":
      Out.String(body, "/magnification "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "n":
      formsperpage := S.Atoi(arg^, 0);
      Out.String(body, "%%FormsPerPage: "); Out.String(body, arg^);
      Out.Ln(body);
      Out.String(body, "/formsperpage "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "o": OutList(arg^)
    | "p":
      IF arg[0] = "l" THEN Out.String(body, "/landscape true def")
      ELSE Out.String(body, "/landscape false def")
      END;
      Out.Ln(body)
    | "t":
    | "w":
      Out.String(body, "/linewidth "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "x":
      Out.String(body, "/xoffset "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "y":
      Out.String(body, "/yoffset "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "A", "J": OpenAccounting(arg)
    | "C":
      IF ~Out.CopyFile(arg^, body) THEN Fatal("can't read ", arg^) END
    | "F": fontdir := arg
    | "H": hostfontdir := arg
    | "L": SetPaths(arg^)
    | "M": SetMarks(arg^)
    | "O": picflag := FALSE
    | "P": Out.String(body, arg^); Out.Ln(body)
    | "R":
      IF ~Request.Save(arg^) THEN
        RoffDiag.Begin; RoffDiag.String("too many requests - ignoring ");
        RoffDiag.String(arg^); Fail(FALSE)
      END
    | "S":
      pointslop := SHORT(Atof(arg^));
      IF pointslop < 0 THEN pointslop := 0 END;
      sflag := TRUE
    | "T": realdev := arg; realIsDev := FALSE
    | "D": tf := body
    | "I": ignore := TRUE
    | "?":
      (* getopt has said what; error(FATAL, "") says nothing more *)
      IF ~ignore THEN RoffDiag.Exit(1) END
    END
  END;
  IF marks # {} THEN
    (* doglobal: the cut marks' procedures, with the resources *)
    IF Out.CopyFile(cutmarksfile^, rf) THEN END;
    Reset
  END
END Options;

(* What is written once, on the first x init, when the resolution is
   known: setup *)
PROCEDURE Setup;
BEGIN
  Request.Write(0, body);
  Out.String(body, "/resolution "); Out.Int(body, res);
  Out.String(body, " def"); Out.Ln(body);
  Out.String(body, "setup"); Out.Ln(body);
  Out.Int(body, encoding); Out.String(body, " setdecoding"); Out.Ln(body);
  IF formsperpage > 1 THEN
    IF ~Out.CopyFile(formfile^, body) THEN Fatal("can't read ", formfile^)
    END;
    Out.Int(body, formsperpage); Out.String(body, " setupforms");
    Out.Ln(body)
  END;
  Out.String(body, "%%EndSetup"); Out.Ln(body)
END Setup;

(* The device's font map and its DESC: fontinit *)
PROCEDURE FontInit;
  VAR dir, path: S.String;
BEGIN
  dir := S.Concat3(fontdir^, "/dev", devname^);
  path := S.Concat(dir^, "/FONTMAP");
  IF ~RoffFontMap.Read(path^, F.fontmap) THEN RoffDiag.Exit(1) END;
  path := S.Concat(dir^, "/DESC");
  F.dev := RoffDev.ReadDesc(path^);
  IF F.dev = NIL THEN
    Fatal("can't open tables for ", path^);
    RoffDiag.Exit(1)  (* even with -I: there is no device to go on with *)
  END;
  F.nfonts := 0;  (* set by x font, in t_fp *)
  nsizes := F.dev.nsizes; pstab := F.dev.sizes; unitwidth := F.dev.unitwidth
END FontInit;

(* x init: t_init *)
PROCEDURE TInit;
BEGIN
  EndText;
  IF ~initialized THEN
    FontInit;
    F.gotspecial := FALSE; F.gotregular := FALSE;
    widthfac := res / F.dev.res;
    IF F.dev.afmfonts & ~sflag THEN pointslop := 0 END;
    IF ~eflag THEN encoding := F.dev.encoding; realencoding := encoding END;
    IF encoding = 5 THEN
      IF languageLevel < 2 THEN languageLevel := 2 END;
      INC(binary)
    END;
    slop := Trunc(LONG(pointslop * res) / Points + 0.5);
    rvslop := Trunc(res * 0.025D0);
    Setup;
    initialized := TRUE
  END;
  hpos := 0; vpos := 0;
  SetSize(TSize(10), 0);
  Reset
END TInit;

(* Ends the page, and begins page pg, the next, or none if pg is -1:
   t_page. The first ends a page that went nowhere. *)
PROCEDURE TPage(pg: INTEGER);
BEGIN
  IF tf = body THEN INC(printed) END;
  EndText;
  Out.String(tf, "_marks"); Out.Ln(tf);
  Out.String(tf, "cleartomark"); Out.Ln(tf);
  Out.String(tf, "showpage"); Out.Ln(tf);
  Out.String(tf, "restore"); Out.Ln(tf);
  Out.String(tf, "%%EndPage: "); Out.Int(tf, lastpg); Out.Char(tf, " ");
  Out.Int(tf, printed); Out.Ln(tf);
  Redirect(pg);
  Out.String(tf, "%%Page: "); Out.Int(tf, pg); Out.Char(tf, " ");
  Out.Int(tf, printed + 1); Out.Ln(tf);
  Out.String(tf, "save"); Out.Ln(tf);
  Out.String(tf, "mark"); Out.Ln(tf);
  Request.Write(printed + 1, tf);
  Out.Int(tf, printed + 1); Out.String(tf, " pagesetup"); Out.Ln(tf);
  SetColor;
  lastpg := pg;
  hpos := 0; vpos := 0;
  Reset;
  seenpage := TRUE
END TPage;

(* The trailer, at the pages' end: done *)
PROCEDURE Done;
BEGIN
  Out.String(body, "%%Trailer"); Out.Ln(body);
  Out.String(body, "done"); Out.Ln(body)
END Done;

(* x: devcntrl *)
PROCEDURE DevCntrl(VAR c: D.Command);
BEGIN
  CASE c.sub OF
  | "i": TInit
  | "T":
    devname := c.arg; F.devname := devname;
    F.ReadDevMap(RealDev());
    IF (F.dev # NIL) & F.dev.afmfonts OR (devname[0] = "p") & (devname[1] = "s")
    THEN
      realIsDev := TRUE
    ELSIF ~realIsDev THEN
      devname := DevName(realdev^)
    END;
    F.devname := devname
  | "t": EndText  (* t_trailer *)
  | "r": res := c.n
  | "f":
    IF c.arg # NIL THEN F.Load(c.n, F.MapDevFont(c.arg), c.file, FALSE, c.flag) END
  | "H":
    IF c.n # FractSize THEN TCharht(c.n, 0) ELSE TCharht(FractSize, c.f) END
  | "S": TSlant(c.n)
  | "X":
    IF S.Equal(c.arg^, "Track") THEN TTrack(c.text^)
    ELSIF S.Equal(c.arg^, "HorScale") THEN horscale := SHORT(Atof(c.text^))
    ELSIF S.Equal(c.arg^, "Sync") THEN
      IF tracked # 0 THEN tracked := -1 END;
      subfont := 0; TSf(TRUE); XyMove(hpos, vpos)
    ELSIF S.Equal(c.arg^, "PSSetup") THEN Out.String(gf, c.text^)
    ELSIF S.Equal(c.arg^, "PS") OR S.Equal(c.arg^, "PostScript") THEN
      EndText; Out.String(tf, c.text^)
    END
  ELSE
    (* x pause and x stop do nothing *)
  END
END DevCntrl;

(* The commands of one input: conv *)
PROCEDURE Conv(r: RoffInput.Reader);
  VAR d: D.Reader; c: D.Command;
BEGIN
  Redirect(-1);
  d := D.New(r);
  LOOP
    D.Next(d, c);
    lineno := c.line;
    CASE c.op OF
    | D.End: EXIT
    | D.Error:
      (* with -I, the message is a warning and the character is passed
         over, as grops passes it over; the C writes the trailer there,
         in the middle of the pages, and goes on (Phase 6.2, #2b) *)
      RoffDiag.Begin; RoffDiag.String(c.msg^); Fail(TRUE)
    | "c":
      IF c.move THEN INC(hpos, c.n) END;
      Put1(ORD(c.ch))
    | "C": Put1s(c.name^)
    | "N": EndText; Oput(c.n); EndText
    | "D":
      EndText;
      (* the drawing: Phase 6.3 *)
      IF (size # lastsize) OR (size = FractSize) & (fractsize # lastfractsize)
          OR (horscale # lasthorscale) THEN
        subfont := 0; TSf(FALSE)
      END
    | "s":
      IF c.n # FractSize THEN SetSize(TSize(c.n), 0)
      ELSE SetSize(FractSize, c.f)
      END
    | "f": SetFont(TFont(c.name^))
    | "H": hpos := c.n
    | "h": INC(hpos, c.n)
    | "V": vpos := c.n
    | "v": INC(vpos, c.n)
    | "w": INC(wordspace)
    | "n": hpos := 0
    | "p": TPage(c.n)
    | "x": DevCntrl(c)
    END
  END;
  lineno := D.Line(d);
  TPage(-1);
  EndText
END Conv;

(* The input files, or standard input: arguments *)
PROCEDURE Arguments(p: Getopt.Parser);
  VAR i: INTEGER; a: S.String; r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  IF p.count = 0 THEN
    Conv(RoffInput.OpenStdin("-"))
  ELSE
    FOR i := 0 TO p.count - 1 DO
      a := Getopt.Operand(p, i);
      IF S.Equal(a^, "-") THEN Conv(RoffInput.OpenStdin("-"))
      ELSIF RoffInput.Open(a^, r, err) THEN Conv(r); RoffInput.Close(r)
      ELSE Fatal("can't open ", a^)
      END
    END
  END
END Arguments;

(* Writes s to standard output *)
PROCEDURE Line(s-: ARRAY OF CHAR);
BEGIN
  RoffOut.String(s); RoffOut.Ln
END Line;

(* The DSC comments, prologue and setup, then the streams: header *)
PROCEDURE Header;
  VAR d: Date.Date; msg: S.String; text: ARRAY 64 OF CHAR; s: Out.Stream;
BEGIN
  Line("%!PS-Adobe-3.0");
  RoffOut.String("%%Creator: "); Line(Creator);
  RoffOut.String("%%CreationDate: ");
  IF ~Date.Get(d, msg) THEN
    (* as grops: after "%%CreationDate: " *)
    Fatal("$SOURCE_DATE_EPOCH: ", msg^);
    Date.Now(d)
  END;
  Date.Ctime(d, text); Line(text);
  IF languageLevel > 1 THEN
    RoffOut.String("%%LanguageLevel: "); RoffOut.Int(languageLevel);
    RoffOut.Ln
  END;
  IF binary > 0 THEN Line("%%DocumentData: Binary") END;
  IF docfonts > 0 THEN Out.Write(df); RoffOut.Ln END;
  RoffOut.String("%%Pages: "); RoffOut.Int(printed); RoffOut.Ln;
  (* %%DocumentMedia: Phase 6.3 *)
  Out.Write(nf); Out.Write(sf);
  Line("%%EndComments");

  Line("%%BeginProlog");
  s := Out.New();
  IF Out.CopyFile(prologue^, s) THEN Out.Write(s)
  ELSE Fatal("can't read ", prologue^)
  END;
  Out.Write(rf);
  Line("%%EndProlog");

  Line("%%BeginSetup");
  Date.Pdf(d, text);
  RoffOut.String("[ /CreationDate "); Line(text);
  RoffOut.String("  /Creator ("); RoffOut.String(Creator); Line(")");
  (* /Author, /Title, /Subject, /Keywords, the bookmarks: Phase 6.3 *)
  Line("/DOCINFO pdfmark");
  Line("/_custompagesetup {");
  (* the TrimBox, BleedBox and CropBox: Phase 6.3 *)
  Out.Write(pf);
  Line("} def");
  Line("/_marks {");
  IF Cut IN marks THEN Line("_cutmarks") END;
  IF Reg IN marks THEN Line("_regmarks") END;
  IF Star IN marks THEN Line("_startargets") END;
  IF Col IN marks THEN Line("_colorbars") END;
  Line("} def");
  Out.Write(gf);
  (* the media's size: Phase 6.3 *)
  Line("mark");
  Out.Write(body);
  Line("%%EOF")
END Header;

(* Appends n to s at i, as %d *)
PROCEDURE PutInt(VAR s: ARRAY OF CHAR; VAR i: LONGINT; n: INTEGER);
  VAR d: ARRAY 12 OF CHAR; k: INTEGER; m: HUGEINT;
BEGIN
  m := n;
  IF m < 0 THEN s[i] := "-"; INC(i); m := -m END;
  k := 0;
  REPEAT d[k] := CHR(ORD("0") + SHORT(SHORT(m MOD 10))); m := m DIV 10; INC(k)
  UNTIL m = 0;
  WHILE k > 0 DO DEC(k); s[i] := d[k]; INC(i) END
END PutInt;

PROCEDURE PutString(VAR s: ARRAY OF CHAR; VAR i: LONGINT; t-: ARRAY OF CHAR);
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE t[j] # 0X DO s[i] := t[j]; INC(i); INC(j) END
END PutString;

(* The accounting record, if -A or -J asked for one: account. A write
   that fails is not reported, as the C's fprintf isn't checked. *)
PROCEDURE Account;
  VAR s: ARRAY 64 OF CHAR; i, pos, n: LONGINT; err: UnixErrors.Error;
BEGIN
  IF acct >= 0 THEN
    i := 0;
    PutString(s, i, " print "); PutInt(s, i, printed); s[i] := 0AX; INC(i);
    PutString(s, i, " copies "); PutInt(s, i, copies); s[i] := 0AX; INC(i);
    pos := 0;
    WHILE (pos < i) & UnixFiles.Write(acct, s, pos, i - pos, n, err)
        & (n > 0) DO
      INC(pos, n)
    END;
    UnixFiles.Close(acct)
  END
END Account;

(* DpostFont's fatal errors *)
PROCEDURE FontFatal(msg-: ARRAY OF CHAR);
BEGIN
  Fatal(msg, "")
END FontFatal;

(* Position n has a font put in it: t_fp's part *)
PROCEDURE Mounted(n: INTEGER);
BEGIN
  IF n = lastfont THEN lastfont := -1; lastsubfont := -1 END
END Mounted;

PROCEDURE Init;
  VAR dir: S.String; i: INTEGER;
BEGIN
  body := Out.New(); gf := Out.New(); rf := Out.New(); sf := Out.New();
  nf := Out.New(); pf := Out.New(); null := Out.Discard(); tf := null;
  dir := RoffData.pstDir;
  prologue := S.Concat(dir^, "/dpost.ps");
  colorfile := S.Concat(dir^, "/color.ps");
  drawfile := S.Concat(dir^, "/draw.ps");
  cutmarksfile := S.Concat(dir^, "/cutmarks.ps");
  formfile := S.Concat(dir^, "/forms.ps");
  baselinefile := S.Concat(dir^, "/baseline.ps");
  fontdir := RoffData.fontDir; hostfontdir := NIL;
  realdev := S.New("post"); devname := S.New(""); realIsDev := FALSE;
  formsperpage := 1; copies := 1; encoding := 0; realencoding := 0;
  languageLevel := 0; binary := 0; res := 0; printed := 0; lastpg := 0;
  slop := 0; rvslop := 0; pointslop := Slop; widthfac := 0;
  eflag := FALSE; sflag := FALSE; ignore := FALSE; picflag := TRUE;
  initialized := FALSE; seenpage := FALSE;
  marks := {}; lineno := 0; acct := -1;
  NEW(olist, 16); nolist := 0;
  font := 0; subfont := 0; size := 1; nsizes := 1; unitwidth := 0;
  fractsize := 0; horscale := 1; pstab := NIL;
  lastx := -1; lastw := 0; lastfractsize := -1; lasthorscale := 1;
  textcount := 0; charcount := 0; stringstart := 0;
  laststrstart := MIN(INTEGER); lastend := 0; wordspace := 0;
  lastAdded := 0X; put1sIndex := 0;
  track := 0; lasttrack := 0; tracked := 0;
  FOR i := 0 TO MaxInternal DO seenfonts[i] := FALSE END;
  df := Out.New(); docfonts := 0; docpos := 0; nfcount := 0; docnames := NIL;
  F.fatal := FontFatal; F.mounted := Mounted;
  hpos := 0; vpos := 0;
  Reset
END Init;

VAR p: Getopt.Parser; name: S.String;

BEGIN
  (* messages are named by the command as it was run, path and all *)
  name := RoffArgs.Get(0); RoffDiag.SetName(name^);
  Init;
  p := Getopt.New(OptNames);
  Options(p);
  F.fontdir := fontdir;
  Arguments(p);
  Done;
  Header;
  Account;
  RoffDiag.Exit(0)
END dpost.
