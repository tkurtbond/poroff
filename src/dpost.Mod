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
(*
 * Copyright 1993 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "dpost.c	1.11	05/06/08 SMI"	 SVr4.0 1.2		*)
(*	from OpenSolaris "misc.c	1.6	05/06/08 SMI"	*)
(*	from OpenSolaris "glob.c	1.5	05/06/08 SMI"	 SVr4.0 1.1		*)
(*	from OpenSolaris "pictures.c	1.7	05/06/08 SMI"	 SVr4.0 1.1		*)
(*	from OpenSolaris "ps_include.c	1.5	05/06/08 SMI"	 SVr4.0 1.3		*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)dpost.c	1.176 (gritter) 8/19/08
 * Sccsid @(#)misc.c	1.14 (gritter) 12/25/06
 * Sccsid @(#)pictures.c	1.7 (gritter) 3/27/07
 * Sccsid @(#)ps_include.c	1.10 (gritter) 10/15/06
 *)

(* dpost: troff's device-independent output, ditroff, as PostScript.
   From heirloom-doctools' troff/troff.d/dpost.d: dpost.c (main,
   options, setpaths, setmarks, setup, arguments, done, account, conv,
   devcntrl, fontinit, reset, t_init, t_page, t_trailer, redirect,
   header), misc.c (error, out_list, in_olist, str_convert, psgetline),
   glob.c, pictures.c and ps_include.c;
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
   resources; the fonts' positions are DpostFont's. Chunk 3 adds
   printencvector, endvec, printencsep, fprintenc and charlib: devps's
   AFM (and OpenType) fonts, with their encoding vectors, the special
   fonts S and S1, the encodings of -e (and the code for 6 and 7,
   reverse video and a baseline, which only Phase 6.3's commands set),
   and charlib. Chunk 4 adds x X SupplyFont, t_supply and
   %%LanguageLevel, its fonts supplied by DpostSupply. Phase 6.3,
   chunk 1, adds t_papersize, t_cutat, boxcmp and pdfbox: x X
   PaperSize, TrimAt, BleedAt and CropAt. Chunk 2 adds t_pdfmark,
   mbs2pdf, orderbookmarks, t_anchor, pref, t_link, t_ulink,
   t_linkcolor, t_linkborder and t_linkborderstyle: x X PDFMark (the
   document's information and its bookmarks), Anchor, Link and ULink,
   with their colors, borders and border styles. Chunk 3 adds conv's
   D, getdraw, getbaseline, drawline, drawellip, drawarc, drawspline,
   beginpath, drawpath, parsebuf, newbaseline, drawtext and settext:
   the drawing functions, x X BeginPath, DrawPath, BeginObject,
   EndObject, NewBaseline, DrawText and SetText. Chunk 4 adds color.c,
   newcolor, setcolor and getcolor: x X SetColor, with reverse video
   (encoding 6); a color "on" nothing is the color alone, with a
   warning (#1c). Chunk 5 adds pictures.c (picture, inlinepic, picopen)
   and ps_include.c (ps_include, copy, _has, addfonts) and psgetline:
   x X PI (PictureInclusion) and InlinePicture, PostScript pictures
   placed in a frame, with their procedures (ps_include.ps) in the
   resources.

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
     mounted, where the C reads tables it hasn't made; the code of
     a character is checked against its font's tables; the strings
     encodings 2, 3 and 5 keep grow as they need to, where the C
     writes past its 2000 bytes (and crashes, under 2 and 3); and
     charlib passes over a character of an AFM font's own, past the
     device's names, which the C looks for in chtab[] past its end;
     with -I, a font to supply that can't be opened is passed over,
     and listed as needed (#4a), where the C reads from a null pointer, and a PFB segment of an
     unknown type is an error, where the C loops; and a TrueType
     font's data past its end is an error, not read.
   - With -I, a font whose supply finds an error is supplied no
     further, its resource ended (#1a); a font named with no type and
     no '/' is looked for as named, its type guessed, where the C
     opens "NAME.(null)" (#2a); and a TrueType font whose unitsPerEm
     is 0 is an error, where the C divides by 0 (#3b).
   - With -I, an unknown character is passed over after its message,
     where the C writes the trailer there and goes on (#2b).
   - The page's length, for the boxes of TrimAt, BleedAt and CropAt
     and the places of bookmarks and anchors, is worked out with the
     resolution when it is needed, where the C's is inf for an x X
     PaperSize before x res (Phase 6.3, chunk 1, #1b).
   - x X LC_CTYPE is passed over: PDFMark's values are read as UTF-8
     whatever the locale (decision 3).
   - Under decision 11, a PDFMark name with no value at the end of the
     input has an empty value, where the C reads past the line's end.
   - The PDFMark Bookmark level messages are on one line, where the
     C's have a newline in them (Phase 6.3, chunk 2, #1b); a byte below
     10H in an anchor's name is written "$0n", where the C writes
     "$ n" (#2b); and ULink's URI has "(", ")" and "\" escaped (#3b).
   - Under decision 11, DrawPath's gray, color and line with no value
     after them write nothing and a warning, where the C writes a null
     pointer.
   - A picture's page, file(n, is the one included, where the C's
     tests for "%%Page: " and "%%EndPage: " want a second blank and so
     include every page (Phase 6.3, chunk 5, #1b); ps_include.ps is
     taken to be in the resources only when it was copied on a page
     printed, where the C's, with -o, can be left out (#2b).
   - Under decision 11, in a picture, an %%EndGlobal with no
     %%BeginGlobal is passed over, where the C writes through a null
     pointer; a first line %!PS- with no blank isn't read past its
     end; a %%LanguageLevel: with no number is passed over, where the
     C uses one it never set; and a picture's name and page have no
     bound, where the C's are 4096 bytes.
   - As RoffDitroff reads them (Phase 6.1), a number that isn't there
     is an error, and lines are counted as they are. *)

IMPORT SYSTEM, Strings, UnixErrors, UnixFiles, RoffArgs, RoffData, RoffDev, RoffDiag,
  RoffFontMap, RoffInput, RoffOut, D := RoffDitroff, Getopt := RoffGetopt,
  Reals := RoffReals, Date := DpostDate, F := DpostFont, Out := DpostOut,
  Request := DpostRequest, Supply := DpostSupply, S := RoffStrings, RoffAfm;

CONST
  DefaultColor = "black";  (* color.c's DEFAULTCOLOR *)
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

  (* a Box's flags *)
  Set = 0; Media = 1;

  MaxBookmarkLevel = 20;

TYPE
  Pairs = POINTER TO ARRAY OF INTEGER;

  (* a string of a line kept, in encodings 2 and 3: Line *)
  KeptLine = RECORD
    str: LONGINT;  (* where in strings it begins *)
    dx: INTEGER;  (* the width of a space in it *)
    spaces: INTEGER;  (* its spaces *)
    start, width: INTEGER  (* its place and width *)
  END;

  (* x X PaperSize's media, and TrimAt's, BleedAt's and CropAt's boxes:
     struct box. val is the left, top, width and height, in the
     input's units; flag has Set if a command set it, and Media if
     PaperSize asked for the media to be set too. *)
  Box = RECORD
    flag: SET;
    val: ARRAY 4 OF INTEGER
  END;

  (* x X PDFMark Bookmark's: Title as the pdfmark has it, title as it
     came; level, and count, of the bookmarks directly under it, worked
     out at the end; closed for BookmarkClosed: struct Bookmark *)
  Bookmark = RECORD
    Title, title: S.String;
    level, count: INTEGER;
    closed: BOOLEAN
  END;
  Bookmarks = POINTER TO ARRAY OF Bookmark;

  (* the fonts in %%DocumentFonts *)
  Names = POINTER TO NameDesc;
  NameDesc = RECORD
    name: S.String;
    next: Names
  END;

  (* a part of a picture, from its byte start up to its byte end:
     ps_include.c's Section *)
  Section = RECORD start, end: LONGINT END;
  Sections = POINTER TO ARRAY OF Section;

  (* an in-line picture, n bytes of data, called name: pictures.c's
     fp_pic *)
  Picture = POINTER TO PictureDesc;
  PictureDesc = RECORD
    name, data: S.String;
    n: LONGINT;
    next: Picture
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
  (* draw.c's and color.c's: the drawing, baseline and color procedures
     are in the resources; a path is being built *)
  gotdraw, gotbaseline, gotcolor, inpath: BOOLEAN;
  (* color.c's: the color wanted, and whether one other than black has
     been *)
  color: ARRAY 500 OF CHAR;
  wantcolor: BOOLEAN;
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
  lastc: INTEGER;  (* the character put1 was given last, for Charlib *)
  downloaded: POINTER TO ARRAY OF BOOLEAN;  (* by character: charlib's *)
  (* encodings 2, 3 and 5's strings, from 0 to strptr-1; 2 and 3's
     strings of the line, from 1 to textcount, and the spaces in them *)
  strings: S.String;
  strptr: LONGINT;
  lines: ARRAY MaxStack + 3 OF KeptLine;
  spacecount: INTEGER;
  put1sIndex: INTEGER;  (* put1s's i *)

  (* x X PaperSize's and the cut boxes *)
  mediasize, trimat, bleedat, cropat: Box;

  (* x X PDFMark's, as the pdfmark has them, or NIL *)
  author, title, subject, keywords: S.String;
  bookmarks: Bookmarks;
  nbookmarks: INTEGER;
  (* the links' looks: "%g %g %g", and the style, or NIL *)
  linkcolor, linkborder, ulinkcolor, ulinkborder,
    linkborderstyle, ulinkborderstyle: S.String;
  floatLimit: LONGREAL;  (* FLT_MAX and half its last place *)

  (* x X Track's: tracked is 1 if the printer has it, -1 if it is to be
     written *)
  track, lasttrack, tracked: INTEGER;

  (* %%DocumentFonts, in df, and %%DocumentNeededResources *)
  seenfonts: ARRAY MaxInternal + 1 OF BOOLEAN;
  df: Out.Stream;
  docfonts, docpos, nfcount: INTEGER;
  docnames: Names;

  (* the in-line pictures, in the order they came; the picture being
     put, pic[0 .. npic-1], read from ppos, and its line,
     line[0 .. nline-1]; ps_include.ps is in the resources *)
  pictures: Picture;
  pic, line: S.String;
  npic, ppos, nline: LONGINT;
  gotinclude: BOOLEAN;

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

(* The text. In encoding 0 (and 6 and 7) each string is written as it
   is made, followed by its place; 1 adds the line's place; 4 gives
   each string's place as a step from the last; 5 is 4 in PostScript's
   binary tokens; 2 and 3 keep a line's strings, split where a space's
   width changes, and write them together at its end. 6, in reverse
   video, and 7, along a baseline, are set by Phase 6.3's commands. *)

(* strings[strptr] := ch, the strings kept growing as they need to:
   the C's strings[] is fixed, and written past (decision 11) *)
PROCEDURE Store(ch: CHAR);
  VAR t: S.String; i: LONGINT;
BEGIN
  IF strptr >= LEN(strings^) THEN
    t := strings; NEW(strings, 2 * LEN(t^));
    FOR i := 0 TO LEN(t^) - 1 DO strings[i] := t[i] END
  END;
  strings[strptr] := ch
END Store;

(* *strptr++ = ch *)
PROCEDURE Add(ch: CHAR);
BEGIN
  Store(ch); INC(strptr)
END Add;

(* The bytes %d writes for n *)
PROCEDURE IntLen(n: INTEGER): INTEGER;
  VAR k: INTEGER; m: HUGEINT;
BEGIN
  k := 1; m := n;
  IF m < 0 THEN INC(k); m := -m END;
  WHILE m >= 10 DO INC(k); m := m DIV 10 END;
  RETURN k
END IntLen;

(* The string kept from strings[i], to its 0X: its length *)
PROCEDURE StrLen(i: LONGINT): INTEGER;
  VAR k: LONGINT;
BEGIN
  k := i;
  WHILE strings[k] # 0X DO INC(k) END;
  RETURN SHORT(k - i)
END StrLen;

(* Writes the string kept from strings[i] *)
PROCEDURE PutStr(i: LONGINT);
BEGIN
  WHILE strings[i] # 0X DO Out.Char(tf, strings[i]); INC(i) END
END PutStr;

(* Writes n as a binary token, and gives the bytes written: putint *)
PROCEDURE BinInt(n: INTEGER): INTEGER;
  VAR m: HUGEINT;
BEGIN
  IF (n >= -128) & (n <= 127) THEN
    Out.Char(tf, CHR(136)); Out.Char(tf, CHR(n MOD 256));
    RETURN 2
  ELSIF (n >= -32768) & (n <= 32767) THEN
    Out.Char(tf, CHR(134)); Out.Char(tf, CHR(n DIV 256 MOD 256));
    Out.Char(tf, CHR(n MOD 256));
    RETURN 3
  ELSE
    m := n;
    Out.Char(tf, CHR(132)); Out.Char(tf, CHR(SHORT(m DIV 1000000H MOD 256)));
    Out.Char(tf, CHR(SHORT(m DIV 10000H MOD 256)));
    Out.Char(tf, CHR(SHORT(m DIV 100H MOD 256))); Out.Char(tf, CHR(SHORT(m MOD 256)));
    RETURN 5
  END
END BinInt;

(* Writes strings[0 .. n-1] as binary tokens of at most 250 bytes, one
   if n is 0: putstring *)
PROCEDURE BinString(n: LONGINT);
  VAR i, j, m: LONGINT;
BEGIN
  i := 0;
  REPEAT
    IF n > 250 THEN m := 250 ELSE m := n END;
    Out.Char(tf, CHR(142)); Out.Char(tf, CHR(m));
    FOR j := i TO i + m - 1 DO Out.Char(tf, strings[j]) END;
    INC(i, m); DEC(n, m)
  UNTIL n <= 0
END BinString;

(* Writes c as \ and its octal digits, at least 3, and gives the bytes
   written: "\\%03o" *)
PROCEDURE Octal(c: INTEGER; VAR t: ARRAY OF CHAR): INTEGER;
  VAR d: ARRAY 12 OF CHAR; k, i: INTEGER;
BEGIN
  k := 0;
  REPEAT d[k] := CHR(ORD("0") + c MOD 8); c := c DIV 8; INC(k) UNTIL c = 0;
  WHILE k < 3 DO d[k] := "0"; INC(k) END;
  t[0] := "\"; i := 1;
  WHILE k > 0 DO DEC(k); t[i] := d[k]; INC(i) END;
  t[i] := 0X;
  RETURN i
END Octal;

(* Begins a string, if none is begun: starttext *)
PROCEDURE StartText;
BEGIN
  IF textcount < 1 THEN
    CASE encoding OF
    | 0, 1, 4, MaxEncoding + 2: Out.Char(tf, "("); charcount := 1
    | 5: strptr := 0
    | 2, 3:
      strptr := 0; spacecount := 0;
      lines[1].str := strptr; lines[1].dx := 0; lines[1].spaces := 0;
      lines[1].start := hpos; lines[1].width := 0;
      charcount := 0
    | MaxEncoding + 1:
      IF lastend = -1 THEN lastend := hpos END;
      Out.Char(tf, "("); charcount := 1
    END;
    textcount := 1;
    stringstart := hpos; lastx := hpos;
    laststrstart := MIN(INTEGER)
  END
END StartText;

(* Writes the strings of encodings 2 and 3, kept for the line *)
PROCEDURE EndLineStrings;
  VAR i, n, m: INTEGER;
BEGIN
  IF (spacecount # 0) OR (textcount # 1) THEN
    n := 0;
    FOR i := textcount TO 1 BY -1 DO
      (* "(%s)%d %d" or "(%s)%d" *)
      m := 2 + StrLen(lines[i].str);
      IF encoding = 2 THEN m := m + IntLen(lines[i].spaces) + 1 + IntLen(lines[i].width)
      ELSE m := m + IntLen(lines[i].dx)
      END;
      IF (i < textcount) & (n + m >= 80) THEN Out.Ln(tf); n := 0 END;
      Out.Char(tf, "("); PutStr(lines[i].str); Out.Char(tf, ")");
      IF encoding = 2 THEN
        Out.Int(tf, lines[i].spaces); Out.Char(tf, " "); Out.Int(tf, lines[i].width)
      ELSE Out.Int(tf, lines[i].dx)
      END;
      n := n + m
    END;
    Out.Char(tf, " ");
    IF lasty # savey THEN
      Out.Int(tf, textcount); Out.Char(tf, " "); Out.Int(tf, stringstart);
      Out.Char(tf, " "); Out.Int(tf, lasty); Out.String(tf, " t")
    ELSE
      Out.Int(tf, textcount); Out.Char(tf, " "); Out.Int(tf, stringstart);
      Out.String(tf, " u")
    END
  ELSE
    Out.Char(tf, "("); PutStr(lines[1].str); Out.Char(tf, ")");
    Out.Int(tf, stringstart);
    IF lasty # savey THEN
      Out.Char(tf, " "); Out.Int(tf, lasty); Out.String(tf, " w")
    ELSE Out.String(tf, " v")
    END
  END;
  Out.Ln(tf);
  savey := lasty
END EndLineStrings;

(* Writes the strings begun, if any: endtext *)
PROCEDURE EndText;
  VAR k: INTEGER;
BEGIN
  IF textcount > 0 THEN
    CASE encoding OF
    | 0:
      Out.Char(tf, ")"); Out.Int(tf, stringstart); Out.String(tf, " t");
      Out.Ln(tf)
    | 4:
      Out.Char(tf, ")");
      IF laststrstart # MIN(INTEGER) THEN
        Out.Int(tf, stringstart - laststrstart); Out.Char(tf, " ")
      END;
      Out.Int(tf, stringstart); Out.String(tf, " t"); Out.Ln(tf)
    | 5:
      BinString(strptr); strptr := 0;
      IF laststrstart # MIN(INTEGER) THEN k := BinInt(stringstart - laststrstart) END;
      k := BinInt(stringstart);
      Out.Char(tf, "t"); Out.Ln(tf)
    | 1, MaxEncoding + 2:
      Out.Char(tf, ")"); Out.Int(tf, stringstart); Out.Char(tf, " ");
      Out.Int(tf, lasty); Out.String(tf, " t"); Out.Ln(tf)
    | 2, 3:
      Store(0X);
      IF encoding = 2 THEN
        lines[textcount].width := Trunc(lastx - lines[textcount].start)
      END;
      EndLineStrings
    | MaxEncoding + 1:
      Out.Char(tf, ")"); Out.Int(tf, stringstart); Out.Char(tf, " ");
      Out.Int(tf, lastend - rvslop); Out.Char(tf, " ");
      Out.Int(tf, Trunc(lastx + 0.5D0) + rvslop); Out.String(tf, " drawrvbox t");
      Out.Ln(tf);
      lastend := Trunc(lastx + 0.5D0 + 2 * rvslop)
    END;
    charcount := 0
  END;
  textcount := 0
END EndText;

(* Ends a string, and begins another where the text is now; in
   encodings 2 and 3, after a word space, a space is kept in the string
   if it is as wide as the last: endstring *)
PROCEDURE EndString;
  VAR dx: INTEGER;
BEGIN
  CASE encoding OF
  | 0, 1, 4, MaxEncoding + 1:
    IF encoding # 4 THEN
      Out.Char(tf, ")"); INC(charcount, 1 + IntCount(stringstart))
    ELSIF laststrstart # MIN(INTEGER) THEN
      Out.Char(tf, ")"); INC(charcount, 1 + IntCount(stringstart - laststrstart))
    ELSE
      Out.Char(tf, ")"); INC(charcount)
    END;
    IF encoding = 4 THEN laststrstart := stringstart END;
    IF charcount >= 60 THEN Out.Ln(tf); charcount := 0 END;
    Out.Char(tf, "("); INC(charcount);
    INC(textcount);
    stringstart := hpos; lastx := hpos
  | 5:
    BinString(strptr); strptr := 0;
    INC(charcount);
    IF laststrstart # MIN(INTEGER) THEN
      INC(charcount, BinInt(stringstart - laststrstart))
    END;
    laststrstart := stringstart;
    INC(textcount);
    stringstart := hpos; lastx := hpos
  | 2, 3:
    IF wordspace = 0 THEN EndText; StartText
    ELSE
      dx := Trunc(hpos - lastx);
      IF spacecount = 0 THEN lines[textcount].dx := dx END;
      INC(spacecount);
      IF lines[textcount].dx # dx THEN
        Add(0X);
        lines[textcount].width := Trunc(lastx - lines[textcount].start);
        INC(textcount); lines[textcount].str := strptr;
        Add(" ");
        lines[textcount].dx := dx; lines[textcount].start := Trunc(lastx);
        lines[textcount].width := 0; lines[textcount].spaces := 1;
        charcount := 1
      ELSE
        Add(" "); INC(lines[textcount].spaces); INC(charcount)
      END;
      lastx := lastx + dx
    END
  | MaxEncoding + 2: EndText; StartText
  END
END EndString;

(* Moves to the text's line: endline *)
PROCEDURE EndLine;
  VAR k: INTEGER;
BEGIN
  EndText;
  IF (encoding = 0) OR (encoding = 4) OR (encoding = MaxEncoding + 1) THEN
    Out.Int(tf, hpos); Out.Char(tf, " "); Out.Int(tf, vpos);
    Out.String(tf, " m"); Out.Ln(tf);
    savey := vpos
  ELSIF encoding = 5 THEN
    k := BinInt(hpos); k := BinInt(vpos); Out.Char(tf, "m"); Out.Ln(tf)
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

(* The paper and the boxes it is cut at *)

(* The sum of two C ints, wrapped as the C's is in practice *)
PROCEDURE Sum(a, b: INTEGER): INTEGER;
  VAR v: LONGINT;
BEGIN
  v := (LONG(a) + b) MOD 100000000H;
  IF v >= 80000000H THEN v := v - 100000000H END;
  RETURN SHORT(v)
END Sum;

(* sscanf's "%d %d ...": the first n ints of text in v, and how many
   there were before one that isn't *)
PROCEDURE ScanInts(text-: ARRAY OF CHAR; VAR v: ARRAY OF INTEGER): INTEGER;
  VAR i, j: LONGINT; k: INTEGER;
BEGIN
  i := 0; k := 0;
  WHILE k < LEN(v) DO
    j := i; v[k] := S.Strtol(text, i);
    IF i = j THEN RETURN k END;
    INC(k)
  END;
  RETURN k
END ScanInts;

(* A warning if box b, set before, is set to something else: boxcmp *)
PROCEDURE BoxCmp(name-: ARRAY OF CHAR; VAR b: Box; v-: ARRAY OF INTEGER);
BEGIN
  IF (Set IN b.flag) & ((v[0] # b.val[0]) OR (v[1] # b.val[1])
      OR (v[2] # b.val[2]) OR (v[3] # b.val[3])) THEN
    RoffDiag.Begin; RoffDiag.String(name);
    RoffDiag.String(" has changed, using new values"); Fail(FALSE)
  END
END BoxCmp;

(* x X PaperSize: the width and height, and whether to set the media:
   t_papersize *)
PROCEDURE TPaperSize(text-: ARRAY OF CHAR);
  VAR v: ARRAY 3 OF INTEGER; b: ARRAY 4 OF INTEGER;
BEGIN
  v[2] := 0;
  IF ScanInts(text, v) < 2 THEN RETURN END;
  b[0] := 0; b[1] := 0; b[2] := v[0]; b[3] := v[1];
  BoxCmp("Media size", mediasize, b);
  mediasize.val[2] := v[0]; mediasize.val[3] := v[1];
  INCL(mediasize.flag, Set);
  IF v[2] # 0 THEN INCL(mediasize.flag, Media) END
END TPaperSize;

(* The page's length in points: the paper's, or 792. The C works it
   out at x X PaperSize, with the resolution then, which is 0 (and the
   length inf) if no x res has come yet; poroff works it out when it is
   needed (#1b). *)
PROCEDURE PageLength(): LONGREAL;
BEGIN
  IF Set IN mediasize.flag THEN RETURN mediasize.val[3] * 72.0D0 / res
  ELSE RETURN 792
  END
END PageLength;

(* x X TrimAt, BleedAt or CropAt, the box called name: t_cutat *)
PROCEDURE TCutAt(name-: ARRAY OF CHAR; VAR b: Box; text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: INTEGER;
BEGIN
  IF ScanInts(text, v) < 4 THEN RETURN END;
  BoxCmp(name, b, v);
  FOR i := 0 TO 3 DO b.val[i] := v[i] END;
  INCL(b.flag, Set)
END TCutAt;

(* The PDF marks: the document's information, bookmarks, anchors and
   links *)

(* s[len] := ch, then a 0X, s growing as it needs to *)
PROCEDURE Put(VAR s: S.String; VAR len: LONGINT; ch: CHAR);
  VAR t: S.String; i: LONGINT;
BEGIN
  IF s = NIL THEN NEW(s, 64)
  ELSIF len + 2 > LEN(s^) THEN
    NEW(t, 2 * LEN(s^));
    FOR i := 0 TO len - 1 DO t[i] := s[i] END;
    s := t
  END;
  s[len] := ch; INC(len); s[len] := 0X
END Put;

(* Neg(n): -n, wrapped as the C's is in practice *)
PROCEDURE Neg(n: INTEGER): INTEGER;
BEGIN
  IF n = MIN(INTEGER) THEN RETURN n ELSE RETURN -n END
END Neg;

(* glibc's mbtowc in a UTF-8 locale for s[i ..], as mbs2pdf calls it,
   with MB_CUR_MAX bytes: the character in wc, and its length; 0 if the
   bytes there are not one. As glibc has it, a character is 1 to 6
   bytes, up to 7FFFFFFFH, and an overlong form or a surrogate is not
   one; a 0X, which ends s, is never part of one. *)
PROCEDURE Mbtowc(s-: ARRAY OF CHAR; i: LONGINT; VAR wc: LONGINT): INTEGER;
  VAR b, n, k: INTEGER; min: LONGINT;
BEGIN
  b := ORD(s[i]);
  IF b < 80H THEN wc := b; RETURN 1
  ELSIF b < 0C0H THEN RETURN 0
  ELSIF b < 0E0H THEN n := 2; wc := b - 0C0H; min := 80H
  ELSIF b < 0F0H THEN n := 3; wc := b - 0E0H; min := 800H
  ELSIF b < 0F8H THEN n := 4; wc := b - 0F0H; min := 10000H
  ELSIF b < 0FCH THEN n := 5; wc := b - 0F8H; min := 200000H
  ELSIF b < 0FEH THEN n := 6; wc := b - 0FCH; min := 4000000H
  ELSE RETURN 0
  END;
  FOR k := 1 TO n - 1 DO
    b := ORD(s[i + k]);
    IF (b < 80H) OR (b >= 0C0H) THEN RETURN 0 END;
    wc := wc * 64 + b - 80H
  END;
  IF (wc < min) OR (wc >= 0D800H) & (wc <= 0DFFFH) THEN RETURN 0 END;
  RETURN n
END Mbtowc;

(* s[i ..] as a pdfmark's string: if it is all printable ASCII, in
   parentheses, with "(", ")" and "\" escaped, broken with "\" and a
   newline after each 60 bytes or so; else in UTF-16, in hexadecimal
   from a byte order mark, with a newline after each 60 digits or so,
   its characters decoded from UTF-8 (decision 3). A byte that does not
   begin a character is passed over after a message, and a character
   beyond the BMP after another: mbs2pdf *)
PROCEDURE Mbs2Pdf(s-: ARRAY OF CHAR; i: LONGINT): S.String;
  CONST Hex = "0123456789ABCDEF";
  VAR t: S.String; j, len, wc: LONGINT; c, n, k: INTEGER;
BEGIN
  j := i;
  WHILE (s[j] >= " ") & (s[j] < 80X) DO INC(j) END;
  t := NIL; len := 0;
  IF s[j] = 0X THEN
    Put(t, len, "("); c := 1;
    WHILE s[i] # 0X DO
      IF (s[i] = "(") OR (s[i] = ")") OR (s[i] = "\") THEN
        Put(t, len, "\"); INC(c)
      END;
      Put(t, len, s[i]); INC(c); INC(i);
      IF c >= 60 THEN Put(t, len, "\"); Put(t, len, 0AX); c := 0 END
    END;
    Put(t, len, ")")
  ELSE
    Put(t, len, "<"); Put(t, len, "F"); Put(t, len, "E"); Put(t, len, "F");
    Put(t, len, "F"); c := 5;
    WHILE s[i] # 0X DO
      n := Mbtowc(s, i, wc);
      IF n = 0 THEN
        RoffDiag.Begin; RoffDiag.String("illegal byte sequence ");
        RoffDiag.Int(ORD(s[i])); RoffDiag.String(" in PDFMark operand");
        Fail(FALSE);
        INC(i)
      ELSE
        INC(i, n);
        IF wc > 0FFFFH THEN
          RoffDiag.Begin;
          RoffDiag.String("only BMP values allowed for PDFMark"); Fail(FALSE)
        ELSE
          FOR k := 3 TO 0 BY -1 DO
            Put(t, len, Hex[SHORT(wc DIV ASH(1, 4 * k) MOD 16)])
          END;
          INC(c, 4);
          IF c >= 60 THEN Put(t, len, 0AX); c := 0 END
        END
      END
    END;
    Put(t, len, ">")
  END;
  RETURN t
END Mbs2Pdf;

(* Ends a DEST pdfmark, its name written, at y points down the page *)
PROCEDURE Dest(y: LONGREAL);
BEGIN
  Out.Ln(tf);
  Out.String(tf, "  /View [/XYZ -4 "); G(tf, PageLength() - y);
  Out.String(tf, " 0]"); Out.Ln(tf);
  Out.String(tf, "/DEST pdfmark"); Out.Ln(tf)
END Dest;

(* x X PDFMark: the document's Author, Title, Subject or Keywords, or a
   Bookmark or BookmarkClosed with its level and title, here: t_pdfmark.
   The C reads past the end of text if the attribute's name ends it,
   with no newline (decision 11); poroff takes its value as "". *)
PROCEDURE TPdfMark(text-: ARRAY OF CHAR);
  VAR i, j, k: LONGINT; name, value: S.String; n: INTEGER;
    b: Bookmarks;
BEGIN
  i := 0;
  WHILE S.IsSpace(text[i]) DO INC(i) END;
  j := i;
  WHILE (text[j] # 0X) & ~S.IsSpace(text[j]) DO INC(j) END;
  name := S.Sub(text, i, j - i);
  IF text[j] # 0X THEN
    INC(j);
    WHILE S.IsSpace(text[j]) DO INC(j) END
  END;
  k := j;
  WHILE (text[k] # 0X) & (text[k] # 0AX) DO INC(k) END;
  value := S.Sub(text, j, k - j);
  IF S.Equal(name^, "Author") THEN author := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Title") THEN title := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Subject") THEN subject := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Keywords") THEN keywords := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Bookmark") OR S.Equal(name^, "BookmarkClosed") THEN
    i := 0; n := S.Strtol(value^, i);
    WHILE S.IsSpace(value[i]) DO INC(i) END;
    IF (n < 0) OR (n > MaxBookmarkLevel) THEN
      RoffDiag.Begin; RoffDiag.String("invalid PDFMark Bookmark level ");
      RoffDiag.Int(n); RoffDiag.String(", maximum is ");
      RoffDiag.Int(MaxBookmarkLevel); Fail(FALSE);
      RETURN
    END;
    IF nbookmarks = LEN(bookmarks^) THEN
      NEW(b, 2 * nbookmarks);
      FOR k := 0 TO nbookmarks - 1 DO b[k] := bookmarks[k] END;
      bookmarks := b
    END;
    bookmarks[nbookmarks].level := n;
    bookmarks[nbookmarks].Title := Mbs2Pdf(value^, i);
    bookmarks[nbookmarks].title := S.Sub(value^, i, LEN(value^));
    bookmarks[nbookmarks].count := 0;
    bookmarks[nbookmarks].closed := S.Equal(name^, "BookmarkClosed");
    INC(nbookmarks);
    EndText;
    Out.String(tf, "[ /Dest /Bookmark$"); Out.Int(tf, nbookmarks - 1);
    IF lasty >= 0 THEN Dest(vpos * 72.0D0 / res) ELSE Dest(-4) END
  ELSE
    RoffDiag.Begin; RoffDiag.String("unknown PDFMark attribute ");
    RoffDiag.String(name^); Fail(FALSE)
  END
END TPdfMark;

(* Each bookmark's count, of the bookmarks directly under it, from the
   levels; a bookmark with no parent at the level above is moved up to
   the first that has one: orderbookmarks *)
PROCEDURE OrderBookmarks;
  VAR counts, refs: ARRAY MaxBookmarkLevel + 1 OF INTEGER;
    i, j, k, t, lvl: INTEGER;
BEGIN
  FOR i := 0 TO MaxBookmarkLevel DO counts[i] := 0; refs[i] := -1 END;
  lvl := 0;
  FOR i := 0 TO nbookmarks DO
    IF i < nbookmarks THEN k := bookmarks[i].level ELSE k := 0 END;
    IF (i = nbookmarks) OR (k <= lvl) THEN
      FOR j := k + 1 TO MaxBookmarkLevel DO
        t := j - 1;
        IF refs[t] >= 0 THEN
          INC(bookmarks[refs[t]].count, counts[j]); refs[t] := -1
        END;
        counts[j] := 0
      END
    END;
    IF (k > 0) & (refs[k - 1] < 0) THEN
      WHILE (k > 0) & (refs[k - 1] < 0) DO DEC(k) END;
      RoffDiag.Begin; RoffDiag.String('PDFMark Bookmark "');
      RoffDiag.String(bookmarks[i].title^); RoffDiag.String('" at level ');
      RoffDiag.Int(bookmarks[i].level);
      RoffDiag.String(" has no direct parent, using level ");
      RoffDiag.Int(k); Fail(FALSE)
    END;
    INC(counts[k]); refs[k] := i; lvl := k
  END
END OrderBookmarks;

(* An anchor's or link's name, text[i ..] to a newline, as part of a
   PostScript name: a letter or digit as it is, and any other byte as
   "$" and its code in two hexadecimal digits: pref, which pads a code
   below 10H with a blank, so ending the name (#2b) *)
PROCEDURE Pref(text-: ARRAY OF CHAR; i: LONGINT);
  CONST Hex = "0123456789abcdef";
  VAR ch: CHAR;
BEGIN
  WHILE (text[i] # 0X) & (text[i] # 0AX) DO
    ch := text[i];
    IF (ch >= "0") & (ch <= "9") OR (ch >= "a") & (ch <= "z")
        OR (ch >= "A") & (ch <= "Z") THEN
      Out.Char(tf, ch)
    ELSE
      Out.Char(tf, "$");
      Out.Char(tf, Hex[ORD(ch) DIV 16]); Out.Char(tf, Hex[ORD(ch) MOD 16])
    END;
    INC(i)
  END
END Pref;

(* x X Anchor: a destination, its place down the page and then, after
   a blank, its name: t_anchor. troff writes "x X Anchor v,h name". *)
PROCEDURE TAnchor(text-: ARRAY OF CHAR);
  VAR i: LONGINT; v: INTEGER;
BEGIN
  i := 0; v := S.Strtol(text, i);
  WHILE (text[i] # 0X) & (text[i] # " ") DO INC(i) END;
  IF text[i] = " " THEN
    EndText;
    Out.String(tf, "[ /Dest /Anchor$"); Pref(text, i + 1);
    IF v >= 0 THEN Dest(v * 72.0D0 / res) ELSE Dest(-4) END
  END
END TAnchor;

(* A link's box, four numbers with commas, and the blank after them,
   in v and text[i]: TRUE if they are there, as t_link and t_ulink
   read them *)
PROCEDURE LinkBox(text-: ARRAY OF CHAR; VAR v: ARRAY OF INTEGER;
  VAR i: LONGINT): BOOLEAN;
  VAR k: INTEGER;
BEGIN
  i := 0; v[0] := S.Strtol(text, i);
  FOR k := 1 TO 3 DO
    IF text[i] = 0X THEN RETURN FALSE END;
    WHILE text[i] = "," DO INC(i) END;
    v[k] := S.Strtol(text, i)
  END;
  WHILE (text[i] # 0X) & (text[i] # " ") DO INC(i) END;
  RETURN text[i] = " "
END LinkBox;

(* A link's /Rect, /Color and /Border or /BS *)
PROCEDURE LinkLook(v-: ARRAY OF INTEGER; color, border, style: S.String);
BEGIN
  Out.String(tf, "/Rect ["); Out.Int(tf, v[0]); Out.Char(tf, " ");
  Out.Int(tf, Neg(v[1])); Out.Char(tf, " "); Out.Int(tf, v[2]);
  Out.Char(tf, " "); Out.Int(tf, Neg(v[3])); Out.Char(tf, "]"); Out.Ln(tf);
  Out.String(tf, "/Color ["); Out.String(tf, color^); Out.Char(tf, "]");
  Out.Ln(tf);
  IF style # NIL THEN
    Out.String(tf, "/BS << "); Out.String(tf, style^); Out.String(tf, " >>")
  ELSE
    Out.String(tf, "/Border ["); Out.String(tf, border^); Out.Char(tf, "]")
  END;
  Out.Ln(tf)
END LinkLook;

(* x X Link: a link to an anchor, its box and then its name: t_link *)
PROCEDURE TLink(text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT;
BEGIN
  IF LinkBox(text, v, i) THEN
    EndText;
    Out.String(tf, "[ /Dest /Anchor$"); Pref(text, i + 1); Out.Ln(tf);
    LinkLook(v, linkcolor, linkborder, linkborderstyle);
    Out.String(tf, "/Subtype /Link"); Out.Ln(tf);
    Out.String(tf, "/ANN pdfmark"); Out.Ln(tf)
  END
END TLink;

(* x X ULink: a link to a URI, its box and then the URI, written as it
   is: t_ulink *)
PROCEDURE TULink(text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT;
BEGIN
  IF LinkBox(text, v, i) THEN
    EndText;
    Out.String(tf, "[ "); LinkLook(v, ulinkcolor, ulinkborder, ulinkborderstyle);
    Out.String(tf, "/Action << /Subtype /URI"); Out.Ln(tf);
    Out.String(tf, "/URI (");
    INC(i);
    (* "(", ")" and "\" escaped, as grops does, where the C writes them
       as they are, and an unbalanced one breaks the string (#3b) *)
    WHILE (text[i] # 0X) & (text[i] # 0AX) DO
      IF (text[i] = "(") OR (text[i] = ")") OR (text[i] = "\") THEN Out.Char(tf, "\") END;
      Out.Char(tf, text[i]); INC(i)
    END;
    Out.String(tf, ") >>"); Out.Ln(tf);
    Out.String(tf, "/Subtype /Link"); Out.Ln(tf);
    Out.String(tf, "/ANN pdfmark"); Out.Ln(tf)
  END
END TULink;

(* strtod's double at s[i], i left after it, or unchanged if there is
   none: blanks, a sign, then digits with a point and an exponent (if
   digits follow its "e"), a hexadecimal one, with "0x", a point and a
   "p" exponent, or "inf", "infinity" or "nan", with "(...)", in any
   case. A decimal numeral of more than 500 bytes is 0. *)
PROCEDURE Strtod(s-: ARRAY OF CHAR; VAR i: LONGINT): LONGREAL;
  VAR j, k, m, n, e, digits: LONGINT; neg, sticky, point: BOOLEAN; x: LONGREAL;
    bits, r, pow: HUGEINT; shift: LONGINT; buf: ARRAY 512 OF CHAR;

  (* ch's value as a hex digit, or -1 *)
  PROCEDURE Hex(ch: CHAR): INTEGER;
  BEGIN
    IF (ch >= "0") & (ch <= "9") THEN RETURN ORD(ch) - ORD("0")
    ELSIF (CAP(ch) >= "A") & (CAP(ch) <= "F") THEN RETURN ORD(CAP(ch)) - ORD("A") + 10
    ELSE RETURN -1
    END
  END Hex;

  (* whether s[j ..] begins with word, in any case *)
  PROCEDURE Word(word-: ARRAY OF CHAR): BOOLEAN;
    VAR m: LONGINT;
  BEGIN
    m := 0;
    WHILE (word[m] # 0X) & (CAP(s[j + m]) = word[m]) DO INC(m) END;
    RETURN word[m] = 0X
  END Word;

BEGIN
  j := i;
  WHILE S.IsSpace(s[j]) DO INC(j) END;
  neg := s[j] = "-";
  IF (s[j] = "-") OR (s[j] = "+") THEN INC(j) END;
  IF Word("INFINITY") OR Word("INF") THEN
    IF Word("INFINITY") THEN i := j + 8 ELSE i := j + 3 END;
    x := MAX(LONGREAL) * 2
  ELSIF Word("NAN") THEN
    i := j + 3; bits := 7FF8000000000000H; x := SYSTEM.VAL(LONGREAL, bits);
    (* glibc also takes "nan(" letters, digits and "_" ")" *)
    IF s[i] = "(" THEN
      k := i + 1;
      WHILE (CAP(s[k]) >= "A") & (CAP(s[k]) <= "Z") OR (s[k] >= "0") & (s[k] <= "9")
          OR (s[k] = "_") DO
        INC(k)
      END;
      IF s[k] = ")" THEN i := k + 1 END
    END
  ELSIF (s[j] = "0") & (CAP(s[j + 1]) = "X")
      & ((Hex(s[j + 2]) >= 0) OR (s[j + 2] = ".") & (Hex(s[j + 3]) >= 0)) THEN
    (* a hex float, its mantissa's first 60 bits in bits, with a sticky
       last bit for any digit past them, so rounding it to a double
       rounds once, as strtod does *)
    k := j + 2; bits := 0; n := 0; sticky := FALSE; point := FALSE;
    LOOP
      IF Hex(s[k]) >= 0 THEN
        IF bits < 1000000000000000H THEN
          bits := bits * 16 + Hex(s[k]);
          IF point THEN DEC(n, 4) END
        ELSE
          IF Hex(s[k]) # 0 THEN sticky := TRUE END;
          IF ~point THEN INC(n, 4) END
        END
      ELSIF (s[k] = ".") & ~point THEN point := TRUE
      ELSE EXIT
      END;
      INC(k)
    END;
    IF sticky THEN bits := bits + 1 - bits MOD 2 END;
    (* rounded here to a double's 53 bits, to the nearest, ties to
       even, so that converting it is exact: on 32-bit x86 the x87 can
       keep all of the conversion's bits, past a double's, until a
       later rounding (Phase 6.3, chunk 6) *)
    shift := 0; pow := 1;
    WHILE bits DIV pow >= 20000000000000H DO pow := pow * 2; INC(shift) END;
    IF shift > 0 THEN
      r := bits MOD pow; bits := bits DIV pow;
      IF (r > pow DIV 2) OR (r = pow DIV 2) & ODD(bits) THEN INC(bits) END;
      INC(n, shift)
    END;
    IF (CAP(s[k]) = "P") THEN
      m := k + 1;
      IF (s[m] = "-") OR (s[m] = "+") THEN INC(m) END;
      IF (s[m] >= "0") & (s[m] <= "9") THEN
        e := 0;
        WHILE (s[m] >= "0") & (s[m] <= "9") DO
          IF e < 100000 THEN e := e * 10 + ORD(s[m]) - ORD("0") END;
          INC(m)
        END;
        IF s[k + 1] = "-" THEN e := -e END;
        INC(n, e); k := m
      END
    END;
    i := k; x := bits;
    IF x # 0 THEN
      WHILE (n > 0) & (x <= MAX(LONGREAL)) DO x := x * 2; DEC(n) END;
      WHILE (n < 0) & (x # 0) DO x := x / 2; INC(n) END
    END
  ELSE
    k := j; digits := 0;
    WHILE (s[k] >= "0") & (s[k] <= "9") DO INC(k); INC(digits) END;
    IF s[k] = "." THEN
      INC(k);
      WHILE (s[k] >= "0") & (s[k] <= "9") DO INC(k); INC(digits) END
    END;
    IF digits = 0 THEN RETURN 0 END;
    IF (s[k] = "e") OR (s[k] = "E") THEN
      n := k + 1;
      IF (s[n] = "-") OR (s[n] = "+") THEN INC(n) END;
      IF (s[n] >= "0") & (s[n] <= "9") THEN
        k := n;
        WHILE (s[k] >= "0") & (s[k] <= "9") DO INC(k) END
      END
    END;
    i := k;
    IF k - j > 500 THEN x := 0
    ELSE
      FOR n := j TO k - 1 DO buf[n - j] := s[n] END;
      buf[k - j] := 0X;
      Strings.StrToLongReal(buf, x)
    END
  END;
  IF neg THEN x := -x END;
  RETURN x
END Strtod;

(* x, a double, as the float it is cut to in C: rounded to the nearest,
   or inf beyond the largest float and half its last place *)
PROCEDURE Float(x: LONGREAL): LONGREAL;
  VAR r: REAL;
BEGIN
  IF (x # x) OR (ABS(x) < floatLimit) THEN r := SHORT(x); RETURN r
  ELSIF x > 0 THEN RETURN MAX(LONGREAL) * 2
  ELSE RETURN -MAX(LONGREAL) * 2
  END
END Float;

(* x X SetLinkColor, SetULinkColor, SetLinkBorder or SetULinkBorder:
   three numbers, read as floats and written with %g: t_linkcolor and
   the rest *)
PROCEDURE Three(text-: ARRAY OF CHAR): S.String;
  VAR s: S.String; t: ARRAY 32 OF CHAR; i, len, m: LONGINT; k: INTEGER;
BEGIN
  s := NIL; len := 0; i := 0;
  FOR k := 0 TO 2 DO
    IF k > 0 THEN Put(s, len, " ") END;
    Reals.G(Float(Strtod(text, i)), t);
    m := 0;
    WHILE t[m] # 0X DO Put(s, len, t[m]); INC(m) END
  END;
  RETURN s
END Three;

(* x X SetBorderStyle or SetUBorderStyle: text to a newline, written
   in a link's /BS: t_linkborderstyle *)
PROCEDURE BorderStyle(text-: ARRAY OF CHAR): S.String;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE (text[k] # 0X) & (text[k] # 0AX) DO INC(k) END;
  RETURN S.Sub(text, 0, k)
END BorderStyle;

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
   lines kept under 80 bytes, and supplied (DpostSupply) or else in
   %%DocumentNeededResources (t_dosupply): documentfont *)
PROCEDURE DocumentFont(name: S.String);
  VAR p: Names; dir: S.String;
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
    dir := S.Concat3(fontdir^, "/dev", devname^);
    IF ~Supply.Do(name^, dir^, encoding, languageLevel) THEN
      NeedResource("font ", name^)
    END
  END
END DocumentFont;

(* The font's PostScript name, from its .name file or its AFM file, the
   first time it is used: documentfonts *)
PROCEDURE DocumentFonts;
  VAR path, word, rd: S.String;
BEGIN
  IF F.mounts[font].afm # NIL THEN
    DocumentFont(F.mounts[font].afm.font.fontname); RETURN
  END;
  rd := RealDev();
  path := S.Concat3(fontdir^, "/dev", rd^);
  path := S.Concat3(path^, "/", F.mounts[font].name^);
  path := S.Concat(path^, ".name");
  IF F.FirstWord(path^, word) THEN DocumentFont(word) END
END DocumentFonts;

(* AFM fonts' encoding vectors *)

(* Writes "/" and the PostScript name, or "(" name ") cvn" if it holds
   a blank, to gf, and gives the bytes written: otf.c's fprintenc *)
PROCEDURE PrintEnc(name-: ARRAY OF CHAR): INTEGER;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (name[i] # 0X) & ~S.IsSpace(name[i]) DO INC(i) END;
  IF name[i] # 0X THEN
    Out.Char(gf, "("); Out.String(gf, name); Out.String(gf, ") cvn");
    RETURN SHORT(S.Length(name)) + 6
  END;
  Out.Char(gf, "/"); Out.String(gf, name);
  RETURN SHORT(S.Length(name)) + 1
END PrintEnc;

(* After a name of an encoding vector, a newline if the line has 60
   bytes, else a blank: printencsep *)
PROCEDURE PrintEncSep(VAR col: INTEGER);
BEGIN
  IF col >= 60 THEN Out.Ln(gf); col := 0 ELSE Out.Char(gf, " "); INC(col) END
END PrintEncSep;

(* "@" intname, and "@" n if n isn't 0 *)
PROCEDURE PutAt(e: F.Afm; n: INTEGER);
BEGIN
  Out.Char(gf, "@"); Out.String(gf, e.intname^);
  IF n # 0 THEN Out.Char(gf, "@"); Out.Int(gf, n) END
END PutAt;

(* "/" fontname "-tmp-@" intname, and "@" n if n isn't 0 *)
PROCEDURE PutTmp(e: F.Afm; n: INTEGER);
BEGIN
  Out.Char(gf, "/"); Out.String(gf, e.font.fontname^); Out.String(gf, "-tmp-");
  PutAt(e, n)
END PutTmp;

(* Ends encoding vector n of e, and defines its font, @intname@n, with
   &intname@n to set it; a special font's characters are adjusted by
   Sdefs or S1defs (in the prologue): endvec *)
PROCEDURE EndVec(e: F.Afm; n: INTEGER);
BEGIN
  Out.String(gf, "] def"); Out.Ln(gf);
  Out.Char(gf, "/"); Out.String(gf, e.font.fontname^); Out.String(gf, " findfont");
  Out.Ln(gf);
  Out.String(gf, "dup length dict begin"); Out.Ln(gf);
  Out.String(gf, "  {1 index /FID ne {def} {pop pop} ifelse} forall"); Out.Ln(gf);
  Out.String(gf, "  /Encoding Encoding-@"); Out.String(gf, e.intname^);
  Out.Char(gf, "@"); Out.Int(gf, n); Out.String(gf, " def"); Out.Ln(gf);
  Out.String(gf, "  currentdict"); Out.Ln(gf);
  Out.String(gf, "end"); Out.Ln(gf);
  IF ODD(e.font.spec DIV RoffAfm.S) OR ODD(e.font.spec DIV RoffAfm.S1) THEN
    PutTmp(e, n); Out.String(gf, " exch definefont pop"); Out.Ln(gf);
    IF ODD(e.font.spec DIV RoffAfm.S) THEN Out.String(gf, "_Sdefsadj"); Out.Ln(gf) END;
    PutTmp(e, n); Out.String(gf, " /"); Out.String(gf, e.font.fontname^);
    Out.Char(gf, "-"); PutAt(e, n);
    IF ODD(e.font.spec DIV RoffAfm.S) THEN Out.String(gf, " Sdefs cf")
    ELSE Out.String(gf, " S1defs cf")
    END;
    Out.Ln(gf);
    PutTmp(e, n); Out.String(gf, " undefinefont"); Out.Ln(gf)
  ELSE
    Out.Char(gf, "/"); Out.String(gf, e.font.fontname^); Out.Char(gf, "-");
    PutAt(e, n); Out.String(gf, " exch definefont pop"); Out.Ln(gf)
  END;
  Out.Char(gf, "/"); PutAt(e, n); Out.String(gf, " /");
  Out.String(gf, e.font.fontname^); Out.Char(gf, "-"); PutAt(e, n);
  Out.String(gf, " def"); Out.Ln(gf);
  Out.Char(gf, "/"); Out.Char(gf, "&"); Out.String(gf, e.intname^);
  IF n # 0 THEN Out.Char(gf, "@"); Out.Int(gf, n) END;
  Out.String(gf, " {"); PutAt(e, n); Out.String(gf, " F} bind def"); Out.Ln(gf)
END EndVec;

(* Writes e's encoding vectors to the global data, and sets its encmap:
   printencvector. The first vector holds the font's ASCII characters
   at their codes, and its other characters, by their place in fitab,
   in the codes from 1 to 31 and those with no ASCII character; each
   vector after it holds the next 256. *)
PROCEDURE PrintEncVector(e: F.Afm);
  VAR a: RoffAfm.Font; i, j, n, col, s, limit: INTEGER; map: RoffDev.Ints;
    name: S.String;

  (* the name of a's character k, or NIL *)
  PROCEDURE Name(k: INTEGER): S.String;
  BEGIN
    IF (k <= 0) OR (k >= a.nchars) OR (a.names = NIL) OR (k >= LEN(a.names^)) THEN
      RETURN NIL
    END;
    RETURN a.names[k]
  END Name;

  (* Writes the next character after the ASCII ones, at code, or
     .notdef if there is none left *)
  PROCEDURE Next(code: INTEGER);
    VAR name: S.String;
  BEGIN
    name := NIL;
    WHILE (s < limit) & (name = NIL) DO
      name := Name(RoffAfm.Fitab(a, s));
      IF name = NIL THEN INC(s) END
    END;
    IF name # NIL THEN
      map[s - 128 + 32] := code;
      col := col + PrintEnc(name^); PrintEncSep(col);
      INC(s)
    ELSE
      col := col + 8; Out.String(gf, "/.notdef"); PrintEncSep(col)
    END
  END Next;

BEGIN
  a := e.font;
  limit := a.nchars + 128 - 32 + F.dev.nnames;
  NEW(map, 256 + F.dev.nnames + a.nchars);
  FOR i := 0 TO SHORT(LEN(map^)) - 1 DO map[i] := 0 END;
  Out.String(gf, "/Encoding-@"); Out.String(gf, e.intname^); Out.String(gf, "@0 [");
  Out.Ln(gf);
  s := 128 - 32;
  col := 8; Out.String(gf, "/.notdef"); PrintEncSep(col);
  FOR j := 1 TO 31 DO Next(j) END;
  col := col + 6; Out.String(gf, "/space"); PrintEncSep(col);
  i := 1;
  WHILE (i < limit) & (i < 256 - 32) DO
    IF i < 128 - 32 THEN name := Name(RoffAfm.Fitab(a, i)) ELSE name := NIL END;
    IF name # NIL THEN col := col + PrintEnc(name^); PrintEncSep(col)
    ELSE Next(i + 32)
    END;
    INC(i)
  END;
  EndVec(e, 0);
  n := 1;
  WHILE s < limit DO
    Out.String(gf, "/Encoding-@"); Out.String(gf, e.intname^); Out.Char(gf, "@");
    Out.Int(gf, n); Out.String(gf, " ["); Out.Ln(gf);
    col := 0;
    FOR i := 0 TO 255 DO Next(i + n * 256) END;
    EndVec(e, n); INC(n)
  END;
  e.encmap := map
END PrintEncVector;

(* Copies the file at path to the resources, on a page printed, and
   gives whether it was copied: doglobal *)
PROCEDURE DoGlobal(path-: ARRAY OF CHAR): BOOLEAN;
  VAR ok: BOOLEAN;
BEGIN
  ok := FALSE;
  IF tf = body THEN ok := Out.CopyFile(path, rf); Reset END;
  RETURN ok
END DoGlobal;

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
    IF F.Readable(path^) & DoGlobal(path^) THEN END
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
    IF (m.afm # NIL) & (m.afm.encmap = NIL) THEN PrintEncVector(m.afm) END;
    seenfonts[fnum] := TRUE
  END;
  IF (cmd = "f") OR (cmd = "s") OR (cmd = "h") THEN
    IF size # FractSize THEN Out.Int(tf, pstab[size - 1]) ELSE G(tf, fractsize) END;
    Out.Char(tf, " ")
  END;
  IF (m.afm # NIL) & (cmd = "F") THEN
    (* "&name", which sets the font, for an AFM font's "@name F" *)
    Out.Char(tf, "&"); Out.String(tf, m.afm.intname^);
    IF subfont # 0 THEN Out.Char(tf, "@"); Out.Int(tf, subfont) END;
    Out.Ln(tf);
    cmd := 0X
  ELSIF (cmd = "f") OR (cmd = "F") OR (cmd = "h") THEN
    IF m.afm # NIL THEN
      Out.Char(tf, "@"); Out.String(tf, m.afm.intname^);
      IF subfont # 0 THEN Out.Char(tf, "@"); Out.Int(tf, subfont) END
    ELSE Out.String(tf, m.name^)
    END;
    Out.Char(tf, " ")
  END;
  IF cmd = "h" THEN G(tf, horscale); Out.Char(tf, " ") END;
  IF cmd # 0X THEN Out.Char(tf, cmd); Out.Ln(tf) END;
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
  VAR old: INTEGER;
BEGIN
  subfont := 0;
  IF lastAdded # "\" THEN Oprep(TRUE) END;
  lastAdded := ch;
  old := charcount;
  CASE encoding OF
  | 5: Add(ch)
  | 2, 3:
    Add(ch); INC(charcount);
    IF (old >= 72) & (ch # "\") THEN Add("\"); Add(0AX); charcount := 0 END
  ELSE
    Out.Char(tf, ch); INC(charcount);
    IF (old >= 72) & (ch # "\") THEN Out.Char(tf, "\"); Out.Ln(tf); charcount := 0 END
  END
END AddChar;

(* Adds code c, not printable ASCII, to the string as an octal escape;
   a code of an AFM font's past 127 by its place in the font's encoding
   vectors, which also sets the vector (subfont): addoctal *)
PROCEDURE AddOctal(c: INTEGER);
  VAR t: ARRAY 16 OF CHAR; n, i: INTEGER; e: F.Afm;
BEGIN
  Oprep(FALSE);
  e := F.mounts[font].afm;
  IF (c >= 128) & (e # NIL) & (e.encmap # NIL) THEN
    IF c - 128 < LEN(e.encmap^) THEN c := e.encmap[c - 128] ELSE c := 0 END;
    subfont := c DIV 256; c := c MOD 256
  ELSE subfont := 0
  END;
  Oprep(TRUE);
  n := Octal(c, t);
  CASE encoding OF
  | 5: Add(CHR(c MOD 256))
  | 2, 3:
    FOR i := 0 TO n - 1 DO Add(t[i]) END;
    INC(charcount, n);
    IF charcount >= 72 THEN Add("\"); Add(0AX); charcount := 0 END
  ELSE
    Out.String(tf, t); INC(charcount, n);
    IF charcount >= 72 THEN Out.Char(tf, "\"); Out.Ln(tf); charcount := 0 END
  END
END AddOctal;

(* Character lastc, given a code below 33 (code): from the PostScript
   procedure for it in the device's charlib, the file named by the
   character (by its code in 3 octal digits, if it is ASCII), copied to
   the resources the first time; with code 2 or more, its .map file is
   written after it. With no file, only the text is ended. charlib *)
PROCEDURE Charlib(code: INTEGER);
  VAR name, file, dir, path: S.String; d: RoffDev.Device; t: ARRAY 16 OF CHAR;
    k: INTEGER; ok: BOOLEAN;
BEGIN
  subfont := 0;
  Oprep(TRUE);
  EndText;
  d := F.dev;
  IF lastc < 128 THEN
    k := Octal(lastc, t); name := S.New(t); name := S.Sub(name^, 1, k - 1)
  ELSIF lastc - 128 < d.nnames THEN name := d.names[lastc - 128]
  ELSE RETURN  (* an AFM font's own character: decision 11 *)
  END;
  IF (downloaded = NIL) OR (LEN(downloaded^) < d.nnames + 128) THEN
    NEW(downloaded, d.nnames + 128);
    FOR k := 0 TO SHORT(LEN(downloaded^)) - 1 DO downloaded[k] := FALSE END
  END;
  (* "only one file exists which needs a name mapping" *)
  IF S.Equal(name^, "LH") THEN file := S.New("LH_uc") ELSE file := name END;
  dir := RealDev(); dir := S.Concat3(fontdir^, "/dev", dir^);
  dir := S.Concat(dir^, "/charlib/");
  IF ~downloaded[lastc] THEN
    path := S.Concat(dir^, file^);
    IF F.Readable(path^) & DoGlobal(path^) THEN
      downloaded[lastc] := TRUE; TSf(FALSE)
    END
  END;
  IF downloaded[lastc] THEN
    XyMove(hpos, vpos);
    Out.Int(tf, Trunc(lastw)); Out.String(tf, " build_"); Out.String(tf, name^);
    Out.Ln(tf);
    IF code # 1 THEN
      path := S.Concat3(dir^, name^, ".map");
      IF F.Readable(path^) & (tf = body) THEN ok := Out.CopyFile(path^, tf) END
    END;
    stringstart := Trunc(hpos + lastw);
    Out.Int(tf, stringstart); Out.Char(tf, " "); Out.Int(tf, vpos);
    Out.String(tf, " m"); Out.Ln(tf);
    savey := vpos
  END
END Charlib;

(* Code c of the font: oput *)
PROCEDURE Oput(c: INTEGER);
BEGIN
  IF (c >= 32) & (c <= 126) THEN
    IF ((c = ORD("(")) OR (c = ORD(")")) OR (c = ORD("\"))) & (encoding # 5) THEN
      AddChar("\")
    END;
    AddChar(CHR(c))
  ELSIF c > 32 THEN AddOctal(c)
  ELSE Charlib(c)
  END;
  lastx := lastx + lastw
END Oput;

(* The index of character c - 32 in font position k's tables, or 0 *)
PROCEDURE Fit(k, c: INTEGER): INTEGER;
  VAR t: RoffDev.Ints;
BEGIN
  t := F.mounts[k].fitab;
  IF (t = NIL) OR (c >= LEN(t^)) THEN RETURN 0 END;
  RETURN t[c]
END Fit;

(* Character c: in the font set, or else in the first special font that
   has it, from smnt on; with its width: put1. As the C does, a
   character from a special font sets horscale back to 1. An AFM font's
   character with no code is given its place in fitab, plus 32, which
   AddOctal finds in its encoding vectors. *)
PROCEDURE Put1(c: INTEGER);
  VAR i, j, k, ofont, code, n: INTEGER; m: F.Mount; x: REAL;
BEGIN
  lastc := c;  (* Charlib needs the character, not its code *)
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
    m := F.mounts[k];
    IF (i < LEN(m.code^)) & (m.code[i] # 0) THEN
      code := m.code[i];
      x := horscale * widthfac;
      IF size # FractSize THEN
        n := (m.width[i] * pstab[size - 1] + unitwidth DIV 2) DIV unitwidth
      ELSE
        lastw := m.width[i] * fractsize; lastw := lastw + unitwidth DIV 2;
        lastw := lastw / unitwidth; n := Trunc(lastw)
      END;
      lastw := x * n;
      IF widthfac = 1 THEN lastw := Trunc(lastw) END;
      IF (track # 0) & (encoding # MaxEncoding + 2) THEN lastw := lastw + track END;
      IF (code = RoffAfm.NoCode) & (m.afm # NIL) THEN code := c + 32 END;
      Oput(code)
    END
  END;
  IF font # ofont THEN SetFont(ofont) END
END Put1;

(* The character named s: put1s. "PS" and a PostScript name is the
   name's character in an AFM font. The last found is tried first. *)
PROCEDURE Put1s(s-: ARRAY OF CHAR);
  VAR d: RoffDev.Device; e: F.Afm; np: RoffAfm.Name; m: INTEGER; ps: S.String;
BEGIN
  IF (s[0] = "P") & (s[1] = "S") & (s[2] # 0X) THEN
    e := F.mounts[font].afm;
    IF e # NIL THEN
      ps := S.Sub(s, 2, S.Length(s) - 2); np := RoffAfm.Find(e.font, ps^);
      IF np # NIL THEN
        m := np.fival[0];
        IF m = RoffAfm.NoCode THEN m := np.fival[1] END;
        IF m # RoffAfm.NoCode THEN Put1(m + 32); RETURN END
      END
    END
  END;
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

(* Drawing: draw.c *)

(* The printer's position is to be set again: resetpos *)
PROCEDURE ResetPos;
BEGIN
  lastx := -(slop + 1); savey := -1; lasty := -1
END ResetPos;

(* Adds the file at path to the resources once, if it can be read:
   getdraw, getbaseline and getcolor. got is set on a page printed, as
   the C sets it when tf is stdout, whether or not the file was read. *)
PROCEDURE GetGlobal(path-: ARRAY OF CHAR; VAR got: BOOLEAN);
BEGIN
  IF ~got & F.Readable(path) & DoGlobal(path) THEN END;
  IF tf = body THEN got := TRUE END
END GetGlobal;

(* Writes n and a blank *)
PROCEDURE Num(n: INTEGER);
BEGIN
  Out.Int(tf, n); Out.Char(tf, " ")
END Num;

(* An ellipse, filled if c is "E", with axes a and b, its left side
   here; then moves to its right side: drawellip *)
PROCEDURE DrawEllip(a, b: INTEGER; c: CHAR);
BEGIN
  IF (a # 0) OR (b # 0) THEN
    Num(hpos); Num(vpos); Num(a); Num(b);
    Out.Char(tf, "D"); Out.Char(tf, c); Out.Ln(tf);
    hpos := Sum(hpos, a);
    ResetPos
  END
END DrawEllip;

(* A line to (hpos+dx, vpos+dy), which it moves to; a line of no length
   is a circle of diameter 1, which moves right 1: drawline *)
PROCEDURE DrawLine(dx, dy: INTEGER);
BEGIN
  IF (dx = 0) & (dy = 0) THEN DrawEllip(1, 1, "e")
  ELSE
    Num(Sum(hpos, dx)); Num(Sum(vpos, dy)); Num(hpos); Out.Int(tf, vpos);
    Out.String(tf, " Dl"); Out.Ln(tf)
  END;
  hpos := Sum(hpos, dx); vpos := Sum(vpos, dy);
  ResetPos
END DrawLine;

(* An arc, counter-clockwise, or clockwise if c is "A", from here, with
   its center at (dx1, dy1) from here and its end at (dx2, dy2) from
   that, which it moves to: drawarc. One with either vector 0 is not
   drawn. *)
PROCEDURE DrawArc(dx1, dy1, dx2, dy2: INTEGER; c: CHAR);
BEGIN
  IF ((dx1 # 0) OR (dy1 # 0)) & ((dx2 # 0) OR (dy2 # 0)) THEN
    Num(hpos); Num(vpos); Num(dx1); Num(dy1); Num(dx2); Num(dy2);
    Out.Char(tf, "D"); Out.Char(tf, c); Out.Ln(tf)
  END;
  hpos := Sum(Sum(hpos, dx1), dx2); vpos := Sum(Sum(vpos, dy1), dy2);
  ResetPos
END DrawArc;

(* A spline through the points v[0 .. nv-1], steps from here in x, y
   pairs, from its first point to its last if flag is 2 (D~), and
   between their middles if it is 1 (Dq), each piece a Ds: drawspline.
   The C reads the points 97 at a time, into x[100] and y[100], and
   draws each 97 as a spline of its own, begun where the last ended;
   so does this. *)
PROCEDURE DrawSpline(v-: ARRAY OF INTEGER; nv: LONGINT; flag: INTEGER);
  CONST Max = 99;  (* sizeof(x)/sizeof(x[0])-1 *)
  VAR x, y: ARRAY Max + 1 OF INTEGER; n, i, lo, hi, j: LONGINT;
BEGIN
  j := 0;
  LOOP
    n := 2;
    WHILE (n < Max) & (j + 1 < nv) DO
      x[n] := v[j]; y[n] := v[j + 1]; INC(j, 2); INC(n)
    END;
    x[0] := hpos; x[1] := hpos; y[0] := vpos; y[1] := vpos;
    FOR i := 1 TO n - 2 DO
      x[i + 1] := Sum(x[i + 1], x[i]); y[i + 1] := Sum(y[i + 1], y[i])
    END;
    x[n] := x[n - 1]; y[n] := y[n - 1];
    IF flag # 1 THEN lo := 0; hi := n - 1 ELSE lo := 1; hi := n - 2 END;
    FOR i := lo TO hi - 1 DO
      Num(x[i]); Num(y[i]); Num(x[i + 1]); Num(y[i + 1]); Num(x[i + 2]);
      Out.Int(tf, y[i + 2]); Out.String(tf, " Ds"); Out.Ln(tf)
    END;
    hpos := x[n]; vpos := y[n];
    IF n < Max THEN EXIT END
  END;
  ResetPos
END DrawSpline;

(* A filled polygon, from here through the steps v[0 .. nv-1], in x, y
   pairs, which leaves the position at its last point: conv's DP *)
PROCEDURE DrawPolygon(v-: ARRAY OF INTEGER; nv: LONGINT);
  VAR i: LONGINT;
BEGIN
  Out.String(tf, "newpath "); Num(hpos); Out.Int(tf, vpos);
  Out.String(tf, " neg moveto"); Out.Ln(tf);
  i := 0;
  WHILE i + 1 < nv DO
    hpos := Sum(hpos, v[i]); vpos := Sum(vpos, v[i + 1]);
    Num(hpos); Out.Int(tf, vpos); Out.String(tf, " neg lineto"); Out.Ln(tf);
    INC(i, 2)
  END;
  Out.String(tf, "closepath fill"); Out.Ln(tf)
END DrawPolygon;

(* D: conv's drawing functions. The drawing procedures are added to the
   resources, and the size set if it has changed. *)
PROCEDURE Draw(VAR c: D.Command);
  VAR i: LONGINT;
BEGIN
  EndText;
  GetGlobal(drawfile^, gotdraw);
  IF (size # lastsize) OR (size = FractSize) & (fractsize # lastfractsize)
      OR (horscale # lasthorscale) THEN
    subfont := 0; TSf(FALSE)
  END;
  CASE c.fn OF
  | "p":
    i := 0;
    WHILE i + 1 < c.nv DO DrawLine(c.v[i], c.v[i + 1]); INC(i, 2) END
  | "P": DrawPolygon(c.v^, c.nv)
  | "l": DrawLine(c.v[0], c.v[1])
  | "c": DrawEllip(c.v[0], c.v[0], "e")
  | "C": DrawEllip(c.v[0], c.v[0], "E")
  | "e", "E": DrawEllip(c.v[0], c.v[1], c.fn)
  | "a", "A": DrawArc(c.v[0], c.v[1], c.v[2], c.v[3], c.fn)
  | "q": DrawSpline(c.v^, c.nv, 1)
  | "~": DrawSpline(c.v^, c.nv, 2)
  | "t": hpos := Sum(hpos, c.v[0])  (* the thickness is ignored *)
  | "F", "f":  (* colors, ignored *)
  END
END Draw;

(* x X BeginPath, or BeginObject if copy, whose text is copied: a path
   to be built of the drawing that follows, begun here: beginpath *)
PROCEDURE BeginPath(text-: ARRAY OF CHAR; copy: BOOLEAN);
BEGIN
  IF ~inpath THEN
    EndText;
    GetGlobal(drawfile^, gotdraw); GetGlobal(colorfile^, gotcolor);
    Out.String(tf, "gsave"); Out.Ln(tf);
    Out.String(tf, "newpath"); Out.Ln(tf);
    Num(hpos); Out.Int(tf, vpos); Out.String(tf, " m"); Out.Ln(tf);
    Out.String(tf, "/inpath true def"); Out.Ln(tf);
    IF copy THEN Out.String(tf, text) END;
    inpath := TRUE
  END
END BeginPath;

(* What follows x X DrawPath, done to the path: parsebuf. Its words,
   split as strtok splits them at blanks and newlines: "stroke",
   "openstroke", "fill", "wfill" and "sfill" draw the path, and a word
   beginning "gray", "color" or "line" sets what the next word gives;
   "reverse..." reverses the path; a word beginning with a quote, and
   the text after it to the next quote or newline, is copied. Other
   words are passed over. Where the next word isn't there, the C writes
   a null pointer with %s, glibc's "(null)", and so does the copied text
   when the quote ends the line; that is left out, with a warning
   (decision 11). *)
PROCEDURE ParseBuf(text-: ARRAY OF CHAR);
  VAR b: S.String; pend, save, p, q: LONGINT; level: INTEGER;

  (* whether ch ends a word: a blank or newline, or with quote a quote
     or newline *)
  PROCEDURE Delim(ch: CHAR; quote: BOOLEAN): BOOLEAN;
  BEGIN
    RETURN (ch = 0AX) OR quote & (ch = '"') OR ~quote & (ch = " ")
  END Delim;

  (* strtok: the next word, from b[from ..], or from where the last
     ended if from < 0; -1 if there is none *)
  PROCEDURE Tok(from: LONGINT; quote: BOOLEAN): LONGINT;
    VAR i, start: LONGINT;
  BEGIN
    IF from < 0 THEN i := save ELSE i := from END;
    WHILE (b[i] # 0X) & Delim(b[i], quote) DO INC(i) END;
    IF b[i] = 0X THEN save := i; RETURN -1 END;
    start := i;
    WHILE (b[i] # 0X) & ~Delim(b[i], quote) DO INC(i) END;
    IF b[i] # 0X THEN b[i] := 0X; save := i + 1 ELSE save := i END;
    RETURN start
  END Tok;

  (* whether the word at p is word, or with prefix, begins with it *)
  PROCEDURE Is(word-: ARRAY OF CHAR; prefix: BOOLEAN): BOOLEAN;
    VAR i: LONGINT;
  BEGIN
    i := 0;
    WHILE (word[i] # 0X) & (b[p + i] = word[i]) DO INC(i) END;
    RETURN (word[i] = 0X) & (prefix OR (b[p + i] = 0X))
  END Is;

  (* writes the word at i *)
  PROCEDURE Word(i: LONGINT);
  BEGIN
    WHILE b[i] # 0X DO Out.Char(tf, b[i]); INC(i) END
  END Word;

  (* the next word, the value of the word at p, written between before
     and after; a warning if there is none *)
  PROCEDURE Arg(before, after: ARRAY OF CHAR);
    VAR a: LONGINT;
  BEGIN
    a := Tok(-1, FALSE);
    IF a >= 0 THEN
      Out.String(tf, before); Word(a); Out.String(tf, after); Out.Ln(tf)
    ELSE
      RoffDiag.Begin; RoffDiag.String("missing value for DrawPath ");
      WHILE b[p] # 0X DO RoffDiag.Char(b[p]); INC(p) END;
      Fail(FALSE)
    END
  END Arg;

  PROCEDURE Line(t: ARRAY OF CHAR);
  BEGIN
    Out.String(tf, t); Out.Ln(tf)
  END Line;

BEGIN
  pend := 0;
  WHILE text[pend] # 0X DO INC(pend) END;
  NEW(b, pend + 1);
  FOR p := 0 TO pend DO b[p] := text[p] END;
  save := 0; level := 0;
  p := Tok(0, FALSE);
  WHILE p >= 0 DO
    IF level = 0 THEN Line("gsave"); INC(level) END;
    IF Is("stroke", FALSE) THEN
      Line("closepath stroke"); Line("grestore"); DEC(level)
    ELSIF Is("openstroke", FALSE) THEN
      Line("stroke"); Line("grestore"); DEC(level)
    ELSIF Is("fill", FALSE) THEN
      Line("eofill"); Line("grestore"); DEC(level)
    ELSIF Is("wfill", FALSE) THEN
      Line("fill"); Line("grestore"); DEC(level)
    ELSIF Is("sfill", FALSE) THEN
      Line("eofill"); Line("grestore"); Line("gsave"); Line("stroke");
      Line("grestore"); DEC(level)
    ELSIF Is("gray", TRUE) THEN Arg("", " setgray")
    ELSIF Is("color", TRUE) THEN Arg("/", " _setcolor")
    ELSIF Is("line", TRUE) THEN Arg("", " resolution mul 2 div setlinewidth")
    ELSIF Is("reverse", TRUE) THEN Line("reversepath")
    ELSIF b[p] = '"' THEN
      WHILE level > 0 DO Line("grestore"); DEC(level) END;
      (* the word's end, cut by strtok, is a blank again, so the text
         runs to the next quote or newline *)
      q := p;
      WHILE b[q] # 0X DO INC(q) END;
      IF q < pend THEN b[q] := " " END;
      p := Tok(p, TRUE);
      IF p >= 0 THEN Word(p); Out.Ln(tf) END
    END;
    p := Tok(-1, FALSE)
  END;
  WHILE level > 0 DO Line("grestore"); DEC(level) END
END ParseBuf;

(* x X DrawPath, or EndObject if copy, whose text is copied: the path
   begun by BeginPath is drawn as the text says: drawpath *)
PROCEDURE DrawPath(text-: ARRAY OF CHAR; copy: BOOLEAN);
BEGIN
  IF inpath THEN
    IF copy THEN Out.String(tf, text) ELSE ParseBuf(text) END;
    Out.String(tf, "grestore"); Out.Ln(tf);
    Out.String(tf, "/inpath false def"); Out.Ln(tf);
    Reset;
    inpath := FALSE
  END
END DrawPath;

(* Writes text[i ..] to its end or a newline *)
PROCEDURE ToLine(text-: ARRAY OF CHAR; i: LONGINT);
BEGIN
  WHILE (text[i] # 0X) & (text[i] # 0AX) DO Out.Char(tf, text[i]); INC(i) END
END ToLine;

(* Where the text of x X NewBaseline or DrawText begins, past blanks
   and colons; at its end or newline if it is empty *)
PROCEDURE BaselineText(text-: ARRAY OF CHAR): LONGINT;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (text[i] = " ") OR (text[i] = ":") DO INC(i) END;
  RETURN i
END BaselineText;

(* x X NewBaseline: the baseline that DrawText's text follows, four
   PostScript procedures: newbaseline *)
PROCEDURE NewBaseline(text-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := BaselineText(text);
  IF (text[i] # 0X) & (text[i] # 0AX) THEN
    EndText;
    GetGlobal(baselinefile^, gotbaseline);
    Out.String(tf, "mark resolution "); ToLine(text, i);
    Out.String(tf, " newbaseline"); Out.Ln(tf);
    TSf(TRUE);
    ResetPos
  END
END NewBaseline;

(* x X DrawText: a PostScript string, its justification and where on
   the baseline it begins, set along the baseline: drawtext *)
PROCEDURE DrawText(text-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := BaselineText(text);
  IF (text[i] # 0X) & (text[i] # 0AX) THEN
    EndText;
    GetGlobal(baselinefile^, gotbaseline);
    XyMove(hpos, vpos);
    Out.String(tf, "mark "); ToLine(text, i);
    Out.String(tf, " drawfunnytext"); Out.Ln(tf);
    ResetPos
  END
END DrawText;

(* x X SetText: the text that follows is set along the baseline the
   text gives, in encoding 7, or, if it gives none, as before: settext.
   The text is written as it is, blanks and newline with it. *)
PROCEDURE SetText(text-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  EndText;
  GetGlobal(baselinefile^, gotbaseline);
  i := 0;
  WHILE text[i] = " " DO INC(i) END;
  IF (text[i] # 0X) & (text[i] # 0AX) THEN
    encoding := MaxEncoding + 2;
    Out.String(tf, "mark resolution "); Out.String(tf, text);
    Out.String(tf, " newbaseline"); Out.Ln(tf)
  ELSE encoding := realencoding
  END;
  Out.Int(tf, encoding); Out.String(tf, " setdecoding"); Out.Ln(tf);
  ResetPos
END SetText;

(* Color: color.c *)

(* x X SetColor: the color wanted from here, in lower case, cut at a
   newline and at 499 bytes as the C's color[500] is, black if it is
   empty: newcolor. Once a color other than black is asked for, every
   color, black too, is set, as in the C. A name followed by "on" and
   nothing else is the name alone, with a warning, where the C asks
   for the color "on" behind it, or for no color behind it if blanks
   follow (PLAN.md, Phase 6.3, chunk 4, #1c). *)
PROCEDURE NewColor(text-: ARRAY OF CHAR);
  VAR i, j, k: LONGINT;
BEGIN
  i := 0;
  WHILE (text[i] = " ") OR (text[i] = ":") DO INC(i) END;
  j := 0;
  WHILE (j < LEN(color) - 1) & (text[i] # 0X) & (text[i] # 0AX) DO
    IF (text[i] >= "A") & (text[i] <= "Z") THEN
      color[j] := CHR(ORD(text[i]) - ORD("A") + ORD("a"))
    ELSE color[j] := text[i]
    END;
    INC(i); INC(j)
  END;
  IF j = 0 THEN COPY(DefaultColor, color) ELSE color[j] := 0X END;
  IF (color[0] >= "a") & (color[0] <= "z") THEN
    i := 0;
    WHILE (color[i] # 0X) & (color[i] # " ") DO INC(i) END;
    k := i;
    WHILE color[k] = " " DO INC(k) END;
    IF (k > i) & (color[k] = "o") & (color[k + 1] = "n") THEN
      INC(k, 2);
      WHILE color[k] = " " DO INC(k) END;
      IF color[k] = 0X THEN
        color[i] := 0X;
        RoffDiag.Begin;
        RoffDiag.String("missing background color in SetColor"); Fail(FALSE)
      END
    END
  END;
  IF color # DefaultColor THEN wantcolor := TRUE END
END NewColor;

(* Sets the color wanted, if one has been: setcolor. A color that
   doesn't begin with a lower case letter is PostScript, written as it
   is; otherwise it is a name, and a second name after it, or after
   "on", is the color behind the text, which is set in reverse video,
   encoding 6. *)
PROCEDURE SetColor;
  VAR newencoding: INTEGER; i: LONGINT;
BEGIN
  IF wantcolor THEN
    EndText;
    GetGlobal(colorfile^, gotcolor);
    lastend := -1;
    newencoding := realencoding;
    IF (color[0] < "a") OR (color[0] > "z") THEN
      Out.String(tf, color); Out.Ln(tf)
    ELSE
      Out.Char(tf, "/");
      i := 0;
      WHILE (color[i] # 0X) & (color[i] # " ") DO Out.Char(tf, color[i]); INC(i) END;
      WHILE color[i] = " " DO INC(i) END;
      IF (color[i] = "o") & (color[i + 1] = "n") & (color[i + 2] = " ") THEN
        INC(i, 3)
      END;
      IF color[i] # 0X THEN
        Out.String(tf, " /");
        WHILE color[i] # 0X DO Out.Char(tf, color[i]); INC(i) END;
        newencoding := MaxEncoding + 1
      END;
      Out.String(tf, " _setcolor"); Out.Ln(tf)
    END;
    IF newencoding # encoding THEN
      encoding := newencoding;
      Out.Int(tf, encoding); Out.String(tf, " setdecoding"); Out.Ln(tf);
      ResetPos
    END
  END
END SetColor;

(* Pictures: pictures.c and ps_include.c. A picture is a PostScript
   file, put on the page by x X PI (or PictureInclusion) between the
   procedures of ps_include.ps, in the resources. The file is read
   whole, into pic[0 .. npic-1], and its lines taken from ppos as
   psgetline takes them, into line[0 .. nline-1], with a 0X after. *)

(* The next line, its "\n", "\r\n" or "\r" with it: psgetline *)
PROCEDURE GetLine(): BOOLEAN;
  VAR ch: CHAR; a: S.String; i: LONGINT; cr: BOOLEAN;
BEGIN
  IF ppos >= npic THEN RETURN FALSE END;
  nline := 0; cr := FALSE;
  LOOP
    IF ppos >= npic THEN EXIT END;
    ch := pic[ppos];
    IF cr & (ch # 0AX) THEN EXIT END;
    IF nline + 1 >= LEN(line^) THEN
      a := line; NEW(line, 2 * LEN(a^));
      FOR i := 0 TO nline - 1 DO line[i] := a[i] END
    END;
    line[nline] := ch; INC(nline); INC(ppos);
    IF ch = 0AX THEN EXIT END;
    IF ch = 0DX THEN cr := TRUE END
  END;
  line[nline] := 0X;
  RETURN TRUE
END GetLine;

(* Whether line has word at at *)
PROCEDURE At(at: LONGINT; word-: ARRAY OF CHAR): BOOLEAN;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE (word[k] # 0X) & (line[at + k] = word[k]) DO INC(k) END;
  RETURN word[k] = 0X
END At;

(* Where the words after word are in line, from at, if line has word
   there followed by a blank or the line's end, or -1: _has *)
PROCEDURE Has(at: LONGINT; word-: ARRAY OF CHAR): LONGINT;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE word[k] # 0X DO
    IF line[at + k] # word[k] THEN RETURN -1 END;
    INC(k)
  END;
  INC(k, at);
  IF (line[k] = " ") OR (line[k] = 09X) OR (line[k] = 0DX)
      OR (line[k] = 0AX) OR (line[k] = 0X) THEN
    WHILE (line[k] = " ") OR (line[k] = 09X) DO INC(k) END;
    RETURN k
  END;
  RETURN -1
END Has;

(* The fonts named in line from at, but "(atend)", in %%DocumentFonts:
   addfonts *)
PROCEDURE AddFonts(at: LONGINT);
  VAR k: LONGINT; ch: CHAR; w: S.String;
BEGIN
  REPEAT
    WHILE (line[at] = " ") OR (line[at] = 09X) DO INC(at) END;
    k := at;
    WHILE (line[k] # 0X) & (line[k] # " ") & (line[k] # 09X)
        & (line[k] # 0AX) & (line[k] # 0DX) DO
      INC(k)
    END;
    ch := line[k];
    IF k > at THEN
      w := S.Sub(line^, at, k - at);
      IF ~S.Equal(w^, "(atend)") THEN DocumentFont(w) END
    END;
    at := k
  UNTIL (ch = 0X) OR (ch = 0AX) OR (ch = 0DX)
END AddFonts;

(* Copies the lines of the picture that begin in s, a blank before each
   that begins with "%": copy *)
PROCEDURE CopySection(s: Section);
  VAR i: LONGINT;
BEGIN
  IF s.end <= s.start THEN RETURN END;
  ppos := s.start;
  WHILE (ppos < s.end) & GetLine() DO
    IF line[0] = "%" THEN Out.Char(tf, " ") END;
    FOR i := 0 TO nline - 1 DO Out.Char(tf, line[i]) END
  END
END CopySection;

(* s with room for twice as many sections *)
PROCEDURE GrowSections(VAR s: Sections);
  VAR t: Sections; i: LONGINT;
BEGIN
  NEW(t, 2 * LEN(s^));
  FOR i := 0 TO LEN(s^) - 1 DO t[i] := s[i] END;
  s := t
END GrowSections;

(* 1 or 0 *)
PROCEDURE Bool(b: BOOLEAN): LONGREAL;
BEGIN
  IF b THEN RETURN 1 ELSE RETURN 0 END
END Bool;

(* Writes "/name x def" *)
PROCEDURE Var(name-: ARRAY OF CHAR; x: LONGREAL);
BEGIN
  Out.Char(tf, "/"); Out.String(tf, name); Out.Char(tf, " "); G(tf, x);
  Out.String(tf, " def"); Out.Ln(tf)
END Var;

(* Puts the picture, read into pic, called name, on the page: its page
   pageno, its middle at (cx, cy) and its size sx by sy, adjusted by ax
   and ay, turned by rot degrees; whited out first, if w, outlined if
   o, and scaled the same in both directions if s. Its bounding box, its
   language level, the fonts and resources it needs, and where its
   prologue, global definitions, page and trailer are, come from its
   comments. An EPS file with a bounding box is put in whole, but for
   its preview. ps_include *)
PROCEDURE PsInclude(name-: ARRAY OF CHAR; pageno: INTEGER;
    w, o, s: BOOLEAN; cx, cy, sx, sy, ax, ay, rot: LONGREAL);
  CONST Normal = 0; Fonts = 1; Resources = 2;
  VAR
    prolog, page, trailer: Section;
    global: Sections;
    nglobal, k, cp: LONGINT;
    llx, lly, urx, ury: LONGREAL;
    lno, epsf, state, indoc, cont, i, n: INTEGER;
    foundpage, hires, inglobal: BOOLEAN;
    path: S.String;

  (* the number at cp, if there is one *)
  PROCEDURE Real(VAR x: LONGREAL): BOOLEAN;
    VAR j: LONGINT; y: LONGREAL;
  BEGIN
    j := cp; y := Strtod(line^, j);
    IF j = cp THEN RETURN FALSE END;
    x := y; cp := j; RETURN TRUE
  END Real;

  (* the four numbers of a bounding box, at cp: as many as there are *)
  PROCEDURE Box;
  BEGIN
    IF Real(llx) & Real(lly) & Real(urx) & Real(ury) THEN END
  END Box;

  (* the int at cp, if there is one *)
  PROCEDURE Int(VAR v: INTEGER): BOOLEAN;
    VAR j: LONGINT; m: INTEGER;
  BEGIN
    j := cp; m := S.Strtol(line^, j);
    IF j = cp THEN RETURN FALSE END;
    v := m; cp := j; RETURN TRUE
  END Int;

  (* the needed resources, or fonts, of a line *)
  PROCEDURE NeedRes;
    VAR f, j: LONGINT; r: S.String;
  BEGIN
    f := Has(cp, "font");
    IF f >= 0 THEN AddFonts(f)
    ELSE
      j := cp;
      WHILE (line[j] # 0X) & (line[j] # 0AX) & (line[j] # 0DX) DO INC(j) END;
      r := S.Sub(line^, cp, j - cp); NeedResource("", r^)
    END;
    cont := Resources
  END NeedRes;

  (* skips a word, and the blanks before it: %*s *)
  PROCEDURE SkipWord;
  BEGIN
    WHILE S.IsSpace(line[cp]) DO INC(cp) END;
    WHILE (line[cp] # 0X) & ~S.IsSpace(line[cp]) DO INC(cp) END
  END SkipWord;

  (* skips n bytes: psskip *)
  PROCEDURE Skip(n: INTEGER);
  BEGIN
    ppos := ppos + n
  END Skip;

BEGIN
  path := S.Concat(RoffData.pstDir^, "/ps_include.ps");
  (* the C takes the procedures to be in the resources once tried,
     even on a page not printed, so that with -o a later picture used
     them undefined; here only on a page printed, as GetGlobal (PLAN.md,
     Phase 6.3, chunk 5, #2b) *)
  GetGlobal(path^, gotinclude);
  llx := 0; lly := 0; urx := 72 * 8.5D0; ury := 72 * 11.0D0;
  prolog.start := 0; prolog.end := 0; page.start := 0; page.end := 0;
  trailer.start := 0;
  global := NIL; nglobal := 0; inglobal := FALSE;
  lno := 0; epsf := 0; state := 0; indoc := 0; cont := Normal; i := 0;
  foundpage := FALSE; hires := FALSE;
  ppos := 0;
  WHILE GetLine() DO
    INC(lno);
    IF (lno = 1) & (line[0] = "%") & (line[1] = "!") & (line[2] = "P")
        & (line[3] = "S") & (line[4] = "-") THEN
      (* the C looks past the line's end for a blank, where there is
         none (decision 11) *)
      k := 0;
      WHILE (k < nline) & ~S.IsSpace(line[k]) DO INC(k) END;
      WHILE (k < nline) & (line[k] # 0AX) & (line[k] # 0DX)
          & S.IsSpace(line[k]) DO
        INC(k)
      END;
      IF (k + 5 <= nline) & (line[k] = "E") & (line[k + 1] = "P")
          & (line[k + 2] = "S") & (line[k + 3] = "F") & (line[k + 4] = "-")
      THEN
        INC(epsf)
      END
    END;
    IF (state = 0) & ((Has(0, "%%EndComments") >= 0) OR (line[0] # "%")
        OR (line[1] = " ") OR (line[1] = 09X) OR (line[1] = 0DX)
        OR (line[1] = 0AX)) THEN
      state := 1
    ELSIF (line[0] = "%") & (line[1] = "%") THEN
      cp := -1;
      IF state # 1 THEN cp := Has(0, "%%+") END;
      IF cp >= 0 THEN
        IF cont = Fonts THEN AddFonts(cp)
        ELSIF cont = Resources THEN NeedRes
        END
      ELSE
        cont := Normal;
        (* the C's has("%%Page: ") and has("%%EndPage: ") want a blank
           after the blank, and so never matched: every page was
           included (#1b) *)
        IF Has(0, "%%Page:") >= 0 THEN
          IF ~foundpage THEN page.start := ppos END;
          cp := 0; SkipWord; SkipWord;
          IF Int(n) THEN i := n END;
          IF i = pageno THEN foundpage := TRUE
          ELSIF foundpage & (page.end <= page.start) THEN page.end := ppos
          END
        ELSIF Has(0, "%%EndPage:") >= 0 THEN
          cp := 0; SkipWord; SkipWord;
          IF Int(n) THEN i := n END;
          IF i = pageno THEN foundpage := TRUE; page.end := ppos END;
          IF ~foundpage THEN page.start := ppos END
        ELSIF (state # 1) & (indoc = 0) & (Has(0, "%%BoundingBox:") >= 0)
            & ~hires THEN
          cp := Has(0, "%%BoundingBox:"); Box;
          IF epsf > 0 THEN INC(epsf) END
        ELSIF (state # 1) & (indoc = 0)
            & (Has(0, "%%HiResBoundingBox:") >= 0) THEN
          cp := Has(0, "%%HiResBoundingBox:"); Box;
          hires := TRUE;
          IF epsf > 0 THEN INC(epsf) END
        ELSIF Has(0, "%%LanguageLevel:") >= 0 THEN
          (* the C takes an int it may not have set (decision 11) *)
          cp := Has(0, "%%LanguageLevel:");
          IF Int(n) & (n > languageLevel) THEN languageLevel := n END
        ELSIF (Has(0, "%%DocumentNeededFonts:") >= 0)
            OR (Has(0, "%%DocumentFonts:") >= 0) THEN
          cp := Has(0, "%%DocumentNeededFonts:");
          IF cp < 0 THEN cp := Has(0, "%%DocumentFonts:") END;
          cont := Fonts; AddFonts(cp)
        ELSIF Has(0, "%%DocumentNeededResources:") >= 0 THEN
          cp := Has(0, "%%DocumentNeededResources:"); NeedRes
        ELSIF (indoc = 0) & ((Has(0, "%%EndProlog") >= 0)
            OR (Has(0, "%%EndSetup") >= 0)
            OR (Has(0, "%%EndDocumentSetup") >= 0)) THEN
          prolog.end := ppos; page.start := ppos
        ELSIF (indoc = 0) & (Has(0, "%%EOF") >= 0) THEN
          ppos := npic  (* the rest is passed over *)
        ELSIF (state = 1) & (indoc = 0) & (Has(0, "%%Trailer") >= 0) THEN
          trailer.start := ppos; state := 2
        ELSIF (state = 1) & (Has(0, "%%BeginDocument:") >= 0) THEN
          INC(indoc)
        ELSIF (state = 1) & (indoc > 0) & (Has(0, "%%EndDocument") >= 0) THEN
          DEC(indoc)
        ELSIF (state = 1) & (Has(0, "%%BeginBinary:") >= 0) THEN
          cp := Has(0, "%%BeginBinary:");
          i := S.Strtol(line^, cp);
          IF i > 0 THEN Skip(i) END
        ELSIF (state = 1) & (Has(0, "%%BeginData:") >= 0) THEN
          cp := Has(0, "%%BeginData:");
          i := S.Strtol(line^, cp);
          IF i > 0 THEN
            WHILE (line[cp] = " ") OR (line[cp] = 09X) DO INC(cp) END;
            WHILE (line[cp] # 0X) & (line[cp] # " ") & (line[cp] # 09X) DO
              INC(cp)
            END;
            WHILE (line[cp] = " ") OR (line[cp] = 09X) DO INC(cp) END;
            IF At(cp, "Bytes") THEN Skip(i)
            ELSIF At(cp, "Lines") THEN
              WHILE (i > 0) & GetLine() DO DEC(i) END;
              DEC(i)
            END
          END
        ELSIF Has(0, "%%BeginGlobal") >= 0 THEN
          IF page.end <= page.start THEN
            IF global = NIL THEN NEW(global, 20)
            ELSIF nglobal = LEN(global^) THEN GrowSections(global)
            END;
            global[nglobal].start := ppos; inglobal := TRUE
          END
        ELSIF Has(0, "%%EndGlobal") >= 0 THEN
          (* the C ends a section never begun, from whatever it finds
             (decision 11) *)
          IF (page.end <= page.start) & inglobal THEN
            global[nglobal].end := ppos; INC(nglobal); inglobal := FALSE
          END
        END
      END
    END
  END;
  IF trailer.start = 0 THEN trailer.start := npic END;
  trailer.end := npic;
  IF page.end <= page.start THEN page.end := trailer.start END;

  Out.String(tf, "_ps_include_head"); Out.Ln(tf);
  Var("llx", llx); Var("lly", lly); Var("urx", urx); Var("ury", ury);
  Var("w", Bool(w)); Var("o", Bool(o)); Var("s", Bool(s));
  Var("cx", cx); Var("cy", cy); Var("sx", sx); Var("sy", sy);
  Var("ax", ax); Var("ay", ay); Var("rot", rot);
  Out.String(tf, "_ps_include_setup"); Out.Ln(tf);
  IF epsf >= 2 THEN
    Out.String(tf, "%%BeginDocument: "); Out.String(tf, name); Out.Ln(tf);
    ppos := 0;
    WHILE GetLine() DO
      IF Has(0, "%%BeginPreview:") >= 0 THEN
        WHILE GetLine() & (Has(0, "%%EndPreview") < 0) DO END
      ELSE
        FOR k := 0 TO nline - 1 DO Out.Char(tf, line[k]) END
      END
    END;
    Out.String(tf, "%%EndDocument"); Out.Ln(tf)
  ELSE
    CopySection(prolog);
    FOR k := 0 TO nglobal - 1 DO CopySection(global[k]) END;
    CopySection(page);
    CopySection(trailer)
  END;
  Out.String(tf, "_ps_include_tail"); Out.Ln(tf)
END PsInclude;

(* x X InlinePicture: the picture kept, under its name *)
PROCEDURE InlinePicture(VAR c: D.Command);
  VAR p, q: Picture;
BEGIN
  NEW(p); p.name := c.file; p.data := c.data; p.n := c.ndata; p.next := NIL;
  IF pictures = NIL THEN pictures := p
  ELSE
    q := pictures;
    WHILE q.next # NIL DO q := q.next END;
    q.next := p
  END
END InlinePicture;

(* Reads the picture called name into pic: the first in-line picture of
   that name, or else the file; FALSE if there is neither: picopen *)
PROCEDURE PicOpen(name-: ARRAY OF CHAR): BOOLEAN;
  VAR p: Picture;
BEGIN
  p := pictures;
  WHILE (p # NIL) & ~S.Equal(p.name^, name) DO p := p.next END;
  IF p # NIL THEN pic := p.data; npic := p.n; RETURN TRUE
  END;
  RETURN F.Slurp(name, pic, npic)
END PicOpen;

(* x X PI or PictureInclusion: poffset:indent:length:totrap:file[(page]:
   height[,width[,yoffset[,xoffset]]][:flags], the first four in the
   input's units, the frame's in inches, or in the input's units where
   a number has no "i" or "," after it. picture *)
PROCEDURE PictureInclusion(text-: ARRAY OF CHAR);
  VAR
    i, k, p: LONGINT; count, poffset, indent, length, totrap, page: INTEGER;
    name, hwo, flags: S.String; frame: ARRAY 4 OF LONGREAL;
    x, adjx, adjy, rot: LONGREAL; whiteout, outline, scaleboth: BOOLEAN;

  (* an int, then a ":" *)
  PROCEDURE Int(VAR v: INTEGER): BOOLEAN;
    VAR j: LONGINT;
  BEGIN
    j := i; v := S.Strtol(text, j);
    IF j = i THEN RETURN FALSE END;
    INC(count); i := j;
    IF text[i] # ":" THEN RETURN FALSE END;
    INC(i); RETURN TRUE
  END Int;

  (* %[^:]: one or more bytes up to a ":", then the ":" *)
  PROCEDURE Field(VAR s: S.String): BOOLEAN;
    VAR j: LONGINT;
  BEGIN
    j := i;
    WHILE (text[i] # 0X) & (text[i] # ":") DO INC(i) END;
    IF i = j THEN RETURN FALSE END;
    s := S.Sub(text, j, i - j); INC(count);
    IF text[i] # ":" THEN RETURN FALSE END;
    INC(i); RETURN TRUE
  END Field;

BEGIN
  IF ~picflag THEN RETURN END;
  EndText;
  i := 0; count := 0; flags := S.New("");
  IF Int(poffset) & Int(indent) & Int(length) & Int(totrap) & Field(name)
      & Field(hwo) & Field(flags) THEN
  END;
  IF count < 6 THEN
    RoffDiag.Begin; RoffDiag.String("too few arguments to specify picture");
    Fail(FALSE); RETURN
  END;
  (* the page, after a "(", where something is before it *)
  page := 1;
  k := 0;
  WHILE (name[k] # 0X) & (name[k] # "(") DO INC(k) END;
  IF (k > 0) & (name[k] = "(") THEN
    p := k + 1; count := S.Strtol(name^, p);
    IF p > k + 1 THEN page := count; name := S.Sub(name^, 0, k) END
  END;
  IF ~PicOpen(name^) THEN
    RoffDiag.Begin; RoffDiag.String("can't open picture file ");
    RoffDiag.String(name^); Fail(FALSE); RETURN
  END;

  frame[0] := -1; frame[1] := -1; frame[2] := 0; frame[3] := 0;
  p := 0; k := 0;
  WHILE (k < 4) & (p >= 0) DO
    IF k > 0 THEN INC(p) END;
    i := p; x := Strtod(hwo^, i);
    IF i > p THEN
      frame[k] := x;
      IF (hwo[i] = "i") OR (hwo[i] = ",") THEN frame[k] := x * res END
    END;
    INC(k);
    WHILE (hwo[p] # 0X) & (hwo[p] # ",") DO INC(p) END;
    IF hwo[p] = 0X THEN p := -1 END
  END;
  IF frame[0] <= 0 THEN frame[0] := totrap END;
  IF frame[1] <= 0 THEN frame[1] := length - indent END;
  frame[3] := frame[3] + poffset + indent;

  adjx := 0.5; adjy := 0.5; rot := 0;
  whiteout := FALSE; outline := FALSE; scaleboth := FALSE;
  k := 0;
  WHILE flags[k] # 0X DO
    CASE flags[k] OF
    | "c": adjx := 0.5; adjy := 0.5
    | "l": adjx := 0
    | "r": adjx := 1
    | "t": adjy := 1
    | "b": adjy := 0
    | "o": outline := TRUE
    | "w": whiteout := TRUE
    | "s": scaleboth := TRUE
    | "a":
      i := k + 1; x := Strtod(flags^, i);
      IF i > k + 1 THEN rot := x ELSE rot := rot + 90 END
    ELSE
    END;
    INC(k)
  END;

  Out.String(tf, "save mark"); Out.Ln(tf);
  Out.String(tf, "[ /NamespacePush pdfmark"); Out.Ln(tf);
  PsInclude(name^, page, whiteout, outline, scaleboth,
    frame[3] + frame[1] / 2, -vpos - frame[2] - frame[0] / 2,
    frame[1], frame[0], adjx, adjy, -rot);
  Out.String(tf, "[ /NamespacePop pdfmark"); Out.Ln(tf);
  Out.String(tf, "cleartomark restore"); Out.Ln(tf);
  XyMove(hpos, vpos);
  TSf(TRUE);
  pic := NIL; npic := 0
END PictureInclusion;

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
    ELSIF S.Equal(c.arg^, "SupplyFont") THEN Supply.Add(c.text^)
    ELSIF S.Equal(c.arg^, "PaperSize") THEN TPaperSize(c.text^)
    ELSIF S.Equal(c.arg^, "TrimAt") THEN TCutAt("Trim size", trimat, c.text^)
    ELSIF S.Equal(c.arg^, "BleedAt") THEN TCutAt("Bleed size", bleedat, c.text^)
    ELSIF S.Equal(c.arg^, "CropAt") THEN TCutAt("Crop size", cropat, c.text^)
    ELSIF S.Equal(c.arg^, "BeginPath") THEN BeginPath(c.text^, FALSE)
    ELSIF S.Equal(c.arg^, "DrawPath") THEN DrawPath(c.text^, FALSE)
    ELSIF S.Equal(c.arg^, "BeginObject") THEN BeginPath(c.text^, TRUE)
    ELSIF S.Equal(c.arg^, "EndObject") THEN DrawPath(c.text^, TRUE)
    ELSIF S.Equal(c.arg^, "NewBaseline") THEN NewBaseline(c.text^)
    ELSIF S.Equal(c.arg^, "DrawText") THEN DrawText(c.text^)
    ELSIF S.Equal(c.arg^, "SetText") THEN SetText(c.text^)
    ELSIF S.Equal(c.arg^, "SetColor") THEN NewColor(c.text^); SetColor
    ELSIF S.Equal(c.arg^, "PDFMark") THEN TPdfMark(c.text^)
    ELSIF S.Equal(c.arg^, "LC_CTYPE") THEN
      (* UTF-8 whatever the locale (decision 3) *)
    ELSIF S.Equal(c.arg^, "Anchor") THEN TAnchor(c.text^)
    ELSIF S.Equal(c.arg^, "Link") THEN TLink(c.text^)
    ELSIF S.Equal(c.arg^, "SetLinkColor") THEN linkcolor := Three(c.text^)
    ELSIF S.Equal(c.arg^, "SetLinkBorder") THEN
      linkborder := Three(c.text^); linkborderstyle := NIL
    ELSIF S.Equal(c.arg^, "SetBorderStyle") THEN
      linkborderstyle := BorderStyle(c.text^)
    ELSIF S.Equal(c.arg^, "SetUBorderStyle") THEN
      ulinkborderstyle := BorderStyle(c.text^)
    ELSIF S.Equal(c.arg^, "ULink") THEN TULink(c.text^)
    ELSIF S.Equal(c.arg^, "SetULinkColor") THEN ulinkcolor := Three(c.text^)
    ELSIF S.Equal(c.arg^, "SetULinkBorder") THEN
      ulinkborder := Three(c.text^); ulinkborderstyle := NIL
    ELSIF S.Equal(c.arg^, "PI") OR S.Equal(c.arg^, "PictureInclusion") THEN
      PictureInclusion(c.text^)
    ELSIF S.Equal(c.arg^, "InlinePicture") THEN InlinePicture(c)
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
    | "D": Draw(c)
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

(* Writes x to standard output as %g *)
PROCEDURE OutG(x: LONGREAL);
  VAR t: ARRAY 32 OF CHAR;
BEGIN
  Reals.G(x, t); RoffOut.String(t)
END OutG;

(* Box b, if set, called name, defined in the global data, and set for
   each page in the custom page setup, or for all at once there:
   pdfbox *)
PROCEDURE PdfBox(name-: ARRAY OF CHAR; VAR b: Box; perpage: BOOLEAN);
BEGIN
  IF Set IN b.flag THEN
    Out.String(gf, "/_"); Out.String(gf, name); Out.String(gf, " [");
    G(gf, b.val[0] * 72.0D0 / res); Out.Char(gf, " ");
    G(gf, PageLength() - Sum(b.val[1], b.val[3]) * 72.0D0 / res); Out.Char(gf, " ");
    G(gf, Sum(b.val[0], b.val[2]) * 72.0D0 / res); Out.Char(gf, " ");
    G(gf, PageLength() - b.val[1] * 72.0D0 / res); Out.String(gf, "] def");
    Out.Ln(gf);
    IF perpage THEN
      RoffOut.String("[ {ThisPage} 1 dict dup /"); RoffOut.String(name);
      RoffOut.String(" _"); RoffOut.String(name); Line(" put /PUT pdfmark")
    ELSE
      Out.String(gf, "[ /"); Out.String(gf, name); Out.String(gf, " _");
      Out.String(gf, name); Out.String(gf, " /PAGES pdfmark"); Out.Ln(gf)
    END
  END
END PdfBox;

(* The DSC comments, prologue and setup, then the streams: header *)
PROCEDURE Header;
  VAR d: Date.Date; msg: S.String; text: ARRAY 64 OF CHAR; s: Out.Stream;
    x, y: LONGREAL; i: INTEGER;
BEGIN
  x := 0; y := 0;
  IF mediasize.flag # {} THEN
    x := mediasize.val[2] * 72.0D0 / res; y := mediasize.val[3] * 72.0D0 / res
  END;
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
  IF Media IN mediasize.flag THEN
    RoffOut.String("%%DocumentMedia: x"); OutG(x); RoffOut.String("y"); OutG(y);
    RoffOut.Char(" "); OutG(x); RoffOut.Char(" "); OutG(y); Line(" 0 () ()")
  END;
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
  IF author # NIL THEN RoffOut.String("  /Author "); Line(author^) END;
  IF title # NIL THEN RoffOut.String("  /Title "); Line(title^) END;
  IF subject # NIL THEN RoffOut.String("  /Subject "); Line(subject^) END;
  IF keywords # NIL THEN RoffOut.String("  /Keywords "); Line(keywords^) END;
  Line("/DOCINFO pdfmark");
  IF nbookmarks > 0 THEN
    OrderBookmarks;
    FOR i := 0 TO nbookmarks - 1 DO
      RoffOut.String("[ /Title "); Line(bookmarks[i].Title^);
      IF bookmarks[i].count # 0 THEN
        RoffOut.String("  /Count ");
        IF bookmarks[i].closed THEN RoffOut.Int(-bookmarks[i].count)
        ELSE RoffOut.Int(bookmarks[i].count)
        END;
        RoffOut.Ln
      END;
      RoffOut.String("  /Dest /Bookmark$"); RoffOut.Int(i); RoffOut.Ln;
      Line("/OUT pdfmark")
    END
  END;
  Line("/_custompagesetup {");
  PdfBox("TrimBox", trimat, TRUE);
  PdfBox("BleedBox", bleedat, TRUE);
  PdfBox("CropBox", cropat, FALSE);
  Out.Write(pf);
  Line("} def");
  Line("/_marks {");
  IF Cut IN marks THEN Line("_cutmarks") END;
  IF Reg IN marks THEN Line("_regmarks") END;
  IF Star IN marks THEN Line("_startargets") END;
  IF Col IN marks THEN Line("_colorbars") END;
  Line("} def");
  Out.Write(gf);
  IF mediasize.flag # {} THEN
    RoffOut.String("/pagebbox [0 0 "); OutG(x); RoffOut.Char(" "); OutG(y);
    Line("] def");
    Line("userdict /gotpagebbox true put");
    IF Media IN mediasize.flag THEN
      RoffOut.String("/setpagedevice where {pop 1 dict dup /PageSize [");
      OutG(x); RoffOut.Char(" "); OutG(y); Line("] put setpagedevice} if")
    END
  END;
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
  pictures := NIL; pic := NIL; npic := 0; NEW(line, 512); nline := 0;
  gotinclude := FALSE;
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
  gotdraw := FALSE; gotbaseline := FALSE; gotcolor := FALSE; inpath := FALSE;
  color := DefaultColor; wantcolor := FALSE;
  marks := {}; lineno := 0; acct := -1;
  mediasize.flag := {}; mediasize.val[0] := 0; mediasize.val[1] := 0;
  trimat.flag := {}; bleedat.flag := {};
  cropat.flag := {};
  author := NIL; title := NIL; subject := NIL; keywords := NIL;
  NEW(bookmarks, 16); nbookmarks := 0;
  linkcolor := S.New("0 0 1"); linkborder := S.New("0 0 1");
  ulinkcolor := S.New("0 0 1"); ulinkborder := S.New("0 0 1");
  linkborderstyle := NIL; ulinkborderstyle := NIL;
  floatLimit := 33554431;  (* (2^25 - 1) * 2^103 *)
  FOR i := 1 TO 103 DO floatLimit := floatLimit * 2 END;
  NEW(olist, 16); nolist := 0;
  font := 0; subfont := 0; size := 1; nsizes := 1; unitwidth := 0;
  fractsize := 0; horscale := 1; pstab := NIL;
  lastx := -1; lastw := 0; lastfractsize := -1; lasthorscale := 1;
  textcount := 0; charcount := 0; stringstart := 0;
  laststrstart := MIN(INTEGER); lastend := 0; wordspace := 0;
  lastAdded := 0X; put1sIndex := 0; lastc := 0; downloaded := NIL;
  NEW(strings, 2000); strptr := 0; spacecount := 0;
  track := 0; lasttrack := 0; tracked := 0;
  FOR i := 0 TO MaxInternal DO seenfonts[i] := FALSE END;
  df := Out.New(); docfonts := 0; docpos := 0; nfcount := 0; docnames := NIL;
  F.fatal := FontFatal; F.mounted := Mounted;
  Supply.rf := rf; Supply.sf := sf; Supply.fatal := FontFatal;
  Supply.need := NeedResource;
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
