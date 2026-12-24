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

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* dpost: troff's device-independent output, ditroff, as PostScript.
   From heirloom-doctools' troff/troff.d/dpost.d: dpost.c (main,
   options, setpaths, setup, arguments, done, account, conv,
   devcntrl, fontinit, reset, t_init, t_page, t_trailer, redirect,
   header), misc.c (error, out_list, in_olist, str_convert, psgetline),
   glob.c, pictures.c and ps_include.c;
   CDDL, as they are. RoffDitroff reads the commands, and DpostCore
   acts on them, with the state dpost shares with dpdf; this is the
   writer of PostScript behind it (Phase 16.4, chunk 1, which moved
   conv, devcntrl, arguments and the procedures that write nothing
   there).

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
   resources. Their reading, which dpdf shares, moved to DpostPicture
   in Phase 16.4, chunk 6.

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

IMPORT UnixErrors, UnixFiles, RoffArgs, RoffData, RoffDev, RoffDiag,
  RoffFontMap, RoffInput, RoffOut, D := RoffDitroff, Getopt := RoffGetopt,
  Reals := RoffReals, Date := DpostDate, F := DpostFont, Out := DpostOut,
  Request := DpostRequest, Supply := DpostSupply, S := RoffStrings, RoffAfm,
  C := DpostCore, Pic := DpostPicture, Convert := DpostConvert;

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



TYPE
  (* a string of a line kept, in encodings 2 and 3: Line *)
  KeptLine = RECORD
    str: LONGINT;  (* where in strings it begins *)
    dx: INTEGER;  (* the width of a space in it *)
    spaces: INTEGER;  (* its spaces *)
    start, width: INTEGER  (* its place and width *)
  END;


  (* the fonts in %%DocumentFonts *)
  Names = POINTER TO NameDesc;
  NameDesc = RECORD
    name: S.String;
    next: Names
  END;

  (* the writer of PostScript: DpostCore's commands, as dpost writes
     them *)
  PsWriter = POINTER TO PsWriterDesc;
  PsWriterDesc = RECORD (C.WriterDesc) END;

  (* told what a picture's comments need *)
  PicListener = POINTER TO PicListenerDesc;
  PicListenerDesc = RECORD (Pic.ListenerDesc) END;

VAR
  (* the streams: the pages (the C's stdout), the global data, the
     resources, the supplied and needed resources, the custom page setup;
     tf, the page's, is body or null *)
  body, gf, rf, sf, nf, pf, tf, null: Out.Stream;

  prologue, colorfile, drawfile, cutmarksfile, formfile, baselinefile,
    fontdir, hostfontdir: S.String;

  formsperpage, copies, encoding, realencoding, languageLevel, binary,
    lastpg, slop, rvslop: INTEGER;
  pointslop, widthfac: REAL;
  eflag, sflag, picflag, initialized, seenpage: BOOLEAN;
  (* draw.c's and color.c's: the drawing, baseline and color procedures
     are in the resources; a path is being built *)
  gotdraw, gotbaseline, gotcolor, inpath: BOOLEAN;
  (* color.c's: the color wanted, and whether one other than black has
     been *)
  color: ARRAY 500 OF CHAR;
  wantcolor: BOOLEAN;
  acct: LONGINT;  (* the accounting file, or -1 *)

  (* what the printer has: reset *)
  lasty, savey, lastfont, lastsubfont, lastsize: INTEGER;
  lastx, lastw, lastfractsize, lasthorscale: REAL;

  (* the strings of text being written *)
  textcount, charcount, stringstart, laststrstart, lastend: INTEGER;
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


  (* x X Track's: tracked is 1 if the printer has it, -1 if it is to be
     written *)
  track, lasttrack, tracked: INTEGER;

  (* %%DocumentFonts, in df, and %%DocumentNeededResources *)
  seenfonts: ARRAY MaxInternal + 1 OF BOOLEAN;
  df: Out.Stream;
  docfonts, docpos, nfcount: INTEGER;
  docnames: Names;

  (* ps_include.ps is in the resources *)
  gotinclude: BOOLEAN;
  picListener: PicListener;

  writer: PsWriter;

(* -o's ranges *)

(* The page's output goes to the pages if page pg is written, else
   nowhere: redirect *)
PROCEDURE Redirect(pg: INTEGER);
BEGIN
  IF (pg >= 0) & C.InOlist(pg) THEN tf := body ELSE tf := null END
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
      lines[1].start := C.hpos; lines[1].width := 0;
      charcount := 0
    | MaxEncoding + 1:
      IF lastend = -1 THEN lastend := C.hpos END;
      Out.Char(tf, "("); charcount := 1
    END;
    textcount := 1;
    stringstart := C.hpos; lastx := C.hpos;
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
        lines[textcount].width := C.Trunc(lastx - lines[textcount].start)
      END;
      EndLineStrings
    | MaxEncoding + 1:
      Out.Char(tf, ")"); Out.Int(tf, stringstart); Out.Char(tf, " ");
      Out.Int(tf, lastend - rvslop); Out.Char(tf, " ");
      Out.Int(tf, C.Trunc(lastx + 0.5D0) + rvslop); Out.String(tf, " drawrvbox t");
      Out.Ln(tf);
      lastend := C.Trunc(lastx + 0.5D0 + 2 * rvslop)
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
    stringstart := C.hpos; lastx := C.hpos
  | 5:
    BinString(strptr); strptr := 0;
    INC(charcount);
    IF laststrstart # MIN(INTEGER) THEN
      INC(charcount, BinInt(stringstart - laststrstart))
    END;
    laststrstart := stringstart;
    INC(textcount);
    stringstart := C.hpos; lastx := C.hpos
  | 2, 3:
    IF C.wordspace = 0 THEN EndText; StartText
    ELSE
      dx := C.Trunc(C.hpos - lastx);
      IF spacecount = 0 THEN lines[textcount].dx := dx END;
      INC(spacecount);
      IF lines[textcount].dx # dx THEN
        Add(0X);
        lines[textcount].width := C.Trunc(lastx - lines[textcount].start);
        INC(textcount); lines[textcount].str := strptr;
        Add(" ");
        lines[textcount].dx := dx; lines[textcount].start := C.Trunc(lastx);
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
    Out.Int(tf, C.hpos); Out.Char(tf, " "); Out.Int(tf, C.vpos);
    Out.String(tf, " m"); Out.Ln(tf);
    savey := C.vpos
  ELSIF encoding = 5 THEN
    k := BinInt(C.hpos); k := BinInt(C.vpos); Out.Char(tf, "m"); Out.Ln(tf)
  END;
  lastx := C.hpos; stringstart := C.hpos; lastend := C.hpos;
  lasty := C.vpos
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

(* The PDF marks: the document's information, bookmarks, anchors and
   links, read by DpostCore *)

(* Ends a DEST pdfmark, its name written, at y points down the page.
   The C writes the view as -4 and PageLength − y, which pdfmark takes
   as it is, though the page's transformation moves the text under -m,
   -a, -x, -y and -p landscape (and ps2pdf moves a link's /Rect with
   it); poroff moves the view as dpdf does, the C's numbers under the
   default options (the user's #3a, Phase 17.10). *)
PROCEDURE Dest(y: LONGREAL);
  VAR m: C.Matrix; px, py, s: LONGREAL;
BEGIN
  Out.Ln(tf);
  IF (C.mag = 1) & (C.aspect = 1) & (C.xoff = 0) & (C.yoff = 0) & ~C.landscape
  THEN px := -4; py := C.PageLength() - y
  ELSE
    IF C.res > 0 THEN s := C.res / 72.0D0 ELSE s := 1 END;
    C.PageMatrix(m); C.Apply(m, -4 * s, -y * s, px, py)
  END;
  Out.String(tf, "  /View [/XYZ "); G(tf, px); Out.Char(tf, " "); G(tf, py);
  Out.String(tf, " 0]"); Out.Ln(tf);
  Out.String(tf, "/DEST pdfmark"); Out.Ln(tf)
END Dest;

(* x X PDFMark: DpostCore's, and a bookmark's destination here *)
PROCEDURE TPdfMark(text-: ARRAY OF CHAR);
BEGIN
  IF C.PdfMark(text) THEN
    EndText;
    Out.String(tf, "[ /Dest /Bookmark$"); Out.Int(tf, C.nbookmarks - 1);
    IF lasty >= 0 THEN Dest(C.vpos * 72.0D0 / C.res) ELSE Dest(-4) END
  END
END TPdfMark;

(* x X Anchor: a destination, its place down the page and then, after
   a blank, its name: t_anchor *)
PROCEDURE TAnchor(text-: ARRAY OF CHAR);
  VAR i: LONGINT; v: INTEGER; name: S.String;
BEGIN
  IF C.AnchorPlace(text, v, i) THEN
    EndText;
    name := C.Pref(text, i);
    Out.String(tf, "[ /Dest /Anchor$"); Out.String(tf, name^);
    IF v >= 0 THEN Dest(v * 72.0D0 / C.res) ELSE Dest(-4) END
  END
END TAnchor;

(* A link's /Rect, /Color and /Border or /BS *)
PROCEDURE LinkLook(v-: ARRAY OF INTEGER; color, border, style: S.String);
BEGIN
  Out.String(tf, "/Rect ["); Out.Int(tf, v[0]); Out.Char(tf, " ");
  Out.Int(tf, C.Neg(v[1])); Out.Char(tf, " "); Out.Int(tf, v[2]);
  Out.Char(tf, " "); Out.Int(tf, C.Neg(v[3])); Out.Char(tf, "]"); Out.Ln(tf);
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
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT; name: S.String;
BEGIN
  IF C.LinkBox(text, v, i) THEN
    EndText;
    name := C.Pref(text, i + 1);
    Out.String(tf, "[ /Dest /Anchor$"); Out.String(tf, name^); Out.Ln(tf);
    LinkLook(v, C.linkcolor, C.linkborder, C.linkborderstyle);
    Out.String(tf, "/Subtype /Link"); Out.Ln(tf);
    Out.String(tf, "/ANN pdfmark"); Out.Ln(tf)
  END
END TLink;

(* x X ULink: a link to a URI, its box and then the URI, written as it
   is: t_ulink *)
PROCEDURE TULink(text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT;
BEGIN
  IF C.LinkBox(text, v, i) THEN
    EndText;
    Out.String(tf, "[ "); LinkLook(v, C.ulinkcolor, C.ulinkborder, C.ulinkborderstyle);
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
    dir := S.Concat3(fontdir^, "/dev", C.devname^);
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
  IF F.mounts[C.font].afm # NIL THEN
    DocumentFont(F.mounts[C.font].afm.font.fontname); RETURN
  END;
  rd := C.RealDev();
  path := S.Concat3(fontdir^, "/dev", rd^);
  path := S.Concat3(path^, "/", F.mounts[C.font].name^);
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
  m := F.mounts[C.font];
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
    IF (C.font = lastfont) & (C.subfont = lastsubfont) THEN cmd := "s"
    ELSIF (C.size = lastsize) & (C.fractsize = lastfractsize) THEN cmd := "F"
    END
  END;
  IF C.horscale # 1 THEN cmd := "h" END;
  IF tf = body THEN
    lastfont := C.font; lastsubfont := C.subfont; lastsize := C.size;
    lastfractsize := C.fractsize; lasthorscale := C.horscale;
    IF ~seenfonts[fnum] THEN DocumentFonts END;
    IF (m.afm # NIL) & (m.afm.encmap = NIL) THEN PrintEncVector(m.afm) END;
    seenfonts[fnum] := TRUE
  END;
  IF (cmd = "f") OR (cmd = "s") OR (cmd = "h") THEN
    IF C.size # FractSize THEN Out.Int(tf, C.pstab[C.size - 1]) ELSE G(tf, C.fractsize) END;
    Out.Char(tf, " ")
  END;
  IF (m.afm # NIL) & (cmd = "F") THEN
    (* "&name", which sets the font, for an AFM font's "@name F" *)
    Out.Char(tf, "&"); Out.String(tf, m.afm.intname^);
    IF C.subfont # 0 THEN Out.Char(tf, "@"); Out.Int(tf, C.subfont) END;
    Out.Ln(tf);
    cmd := 0X
  ELSIF (cmd = "f") OR (cmd = "F") OR (cmd = "h") THEN
    IF m.afm # NIL THEN
      Out.Char(tf, "@"); Out.String(tf, m.afm.intname^);
      IF C.subfont # 0 THEN Out.Char(tf, "@"); Out.Int(tf, C.subfont) END
    ELSE Out.String(tf, m.name^)
    END;
    Out.Char(tf, " ")
  END;
  IF cmd = "h" THEN G(tf, C.horscale); Out.Char(tf, " ") END;
  IF cmd # 0X THEN Out.Char(tf, cmd); Out.Ln(tf) END;
  IF (m.height # 0) OR (m.slant # 0) THEN
    Out.Int(tf, m.slant); Out.Char(tf, " ");
    IF m.height # 0 THEN G(tf, m.height)
    ELSIF C.size # FractSize THEN G(tf, C.pstab[C.size - 1])
    ELSE G(tf, C.fractsize)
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
    C.Fail(TRUE);
    RETURN  (* with -I: decision 11 *)
  END;
  IF (F.mounts[n].name = NIL) & (F.mounts[n].number = 0) THEN F.LoadDefault END;
  IF (F.mounts[n].name = NIL) & (F.mounts[n].number = 0) THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.Int(n);
    RoffDiag.String(" not loaded: check 'dpost' input for 'x font ");
    RoffDiag.Int(n); RoffDiag.String(" XXX' before 'f"); RoffDiag.Int(n);
    RoffDiag.Char("'"); C.Fail(TRUE)
  END;
  C.font := n; C.subfont := 0;
  C.horscale := 1; lasthorscale := 1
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
      C.Fail(TRUE)
    END;
    IF ~F.gotspecial OR ~F.gotregular THEN F.LoadSpecial END
  END;
  IF tracked # 0 THEN tracked := -1 END;
  track := 0;
  RETURN n
END TFont;

(* setsize *)
PROCEDURE SetSize(n: INTEGER; f: REAL);
BEGIN
  C.size := n; C.fractsize := f;
  C.horscale := 1; lasthorscale := 1
END SetSize;

(* x Height: t_charht *)
PROCEDURE TCharht(n: INTEGER; f: REAL);
BEGIN
  IF n = FractSize THEN F.mounts[C.font].height := f
  ELSIF (C.size # FractSize) & (C.pstab # NIL) & (n = C.pstab[C.size - 1]) THEN
    (* the C compares n with pstab[-24] at a fractional size, and before
       x init through a null pointer: decision 11 *)
    F.mounts[C.font].height := 0
  ELSE F.mounts[C.font].height := n
  END;
  lastfont := -1; lastsubfont := -1
END TCharht;

(* x Slant: t_slant *)
PROCEDURE TSlant(n: INTEGER);
BEGIN
  F.mounts[C.font].slant := n;
  lastfont := -1; lastsubfont := -1
END TSlant;

(* Moves to (x, y), on the page: xymove *)
PROCEDURE XyMove(x, y: INTEGER);
BEGIN
  C.hpos := x; C.vpos := y;
  Out.Int(tf, C.hpos); Out.Char(tf, " "); Out.Int(tf, C.vpos);
  Out.String(tf, " m"); Out.Ln(tf);
  lastx := C.hpos; lasty := C.vpos; savey := C.vpos
END XyMove;

(* Characters *)

(* What is to be set before the next character: oprep; stext, before
   one in a string *)
PROCEDURE Oprep(stext: BOOLEAN);
BEGIN
  IF textcount > MaxStack THEN EndText END;
  IF (C.font # lastfont) OR (C.size # lastsize) OR (C.subfont # lastsubfont)
      OR (C.size = FractSize) & (C.fractsize # lastfractsize)
      OR (C.horscale # lasthorscale) THEN
    TSf(FALSE)
  END;
  IF tracked < 0 THEN TStrack END;
  IF C.vpos # lasty THEN EndLine END;
  IF stext THEN
    StartText;
    IF ABS(C.hpos - lastx) > slop THEN EndString END
  END;
  C.wordspace := 0
END Oprep;

(* Adds ch to the string: addchar *)
PROCEDURE AddChar(ch: CHAR);
  VAR old: INTEGER;
BEGIN
  C.subfont := 0;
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
  e := F.mounts[C.font].afm;
  IF (c >= 128) & (e # NIL) & (e.encmap # NIL) THEN
    IF c - 128 < LEN(e.encmap^) THEN c := e.encmap[c - 128] ELSE c := 0 END;
    C.subfont := c DIV 256; c := c MOD 256
  ELSE C.subfont := 0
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
  C.subfont := 0;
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
  dir := C.RealDev(); dir := S.Concat3(fontdir^, "/dev", dir^);
  dir := S.Concat(dir^, "/charlib/");
  IF ~downloaded[lastc] THEN
    path := S.Concat(dir^, file^);
    IF F.Readable(path^) & DoGlobal(path^) THEN
      downloaded[lastc] := TRUE; TSf(FALSE)
    END
  END;
  IF downloaded[lastc] THEN
    XyMove(C.hpos, C.vpos);
    Out.Int(tf, C.Trunc(lastw)); Out.String(tf, " build_"); Out.String(tf, name^);
    Out.Ln(tf);
    IF code # 1 THEN
      path := S.Concat3(dir^, name^, ".map");
      IF F.Readable(path^) & (tf = body) THEN ok := Out.CopyFile(path^, tf) END
    END;
    stringstart := C.Trunc(C.hpos + lastw);
    Out.Int(tf, stringstart); Out.Char(tf, " "); Out.Int(tf, C.vpos);
    Out.String(tf, " m"); Out.Ln(tf);
    savey := C.vpos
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
PROCEDURE Put1(c: INTEGER): BOOLEAN;
  VAR i, j, k, ofont, code, n: INTEGER; m: F.Mount; x: REAL;
BEGIN
  lastc := c;  (* Charlib needs the character, not its code *)
  DEC(c, 32);
  IF c <= 0 THEN RETURN TRUE END;
  k := C.font; ofont := C.font;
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
      x := C.horscale * widthfac;
      IF C.size # FractSize THEN
        n := (m.width[i] * C.pstab[C.size - 1] + C.unitwidth DIV 2) DIV C.unitwidth
      ELSE
        lastw := m.width[i] * C.fractsize; lastw := lastw + C.unitwidth DIV 2;
        lastw := lastw / C.unitwidth; n := C.Trunc(lastw)
      END;
      lastw := x * n;
      IF widthfac = 1 THEN lastw := C.Trunc(lastw) END;
      IF (track # 0) & (encoding # MaxEncoding + 2) THEN lastw := lastw + track END;
      IF (code = RoffAfm.NoCode) & (m.afm # NIL) THEN code := c + 32 END;
      Oput(code); i := -1
    END
  END;
  IF C.font # ofont THEN SetFont(ofont) END;
  RETURN i = -1
END Put1;

(* The character named s: put1s. "PS" and a PostScript name is the
   name's character in an AFM font. The last found is tried first. *)
PROCEDURE Put1s(s-: ARRAY OF CHAR);
  VAR d: RoffDev.Device; e: F.Afm; np: RoffAfm.Name; m: INTEGER; ps: S.String;
BEGIN
  IF (s[0] = "P") & (s[1] = "S") & (s[2] # 0X) THEN
    e := F.mounts[C.font].afm;
    IF e # NIL THEN
      ps := S.Sub(s, 2, S.Length(s) - 2); np := RoffAfm.Find(e.font, ps^);
      IF np # NIL THEN
        m := np.fival[0];
        IF m = RoffAfm.NoCode THEN m := np.fival[1] END;
        IF m # RoffAfm.NoCode THEN
          IF ~Put1(m + 32) THEN C.NoFont(s) END;
          RETURN
        END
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
  IF put1sIndex >= d.nnames THEN put1sIndex := 0; C.NoFont(s)
  ELSIF ~Put1(put1sIndex + 128) THEN C.NoFont(s)
  END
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
    Num(C.hpos); Num(C.vpos); Num(a); Num(b);
    Out.Char(tf, "D"); Out.Char(tf, c); Out.Ln(tf);
    C.hpos := C.Sum(C.hpos, a);
    ResetPos
  END
END DrawEllip;

(* A line to (hpos+dx, vpos+dy), which it moves to; a line of no length
   is a circle of diameter 1, which moves right 1: drawline *)
PROCEDURE DrawLine(dx, dy: INTEGER);
BEGIN
  IF (dx = 0) & (dy = 0) THEN DrawEllip(1, 1, "e")
  ELSE
    Num(C.Sum(C.hpos, dx)); Num(C.Sum(C.vpos, dy)); Num(C.hpos); Out.Int(tf, C.vpos);
    Out.String(tf, " Dl"); Out.Ln(tf)
  END;
  C.hpos := C.Sum(C.hpos, dx); C.vpos := C.Sum(C.vpos, dy);
  ResetPos
END DrawLine;

(* An arc, counter-clockwise, or clockwise if c is "A", from here, with
   its center at (dx1, dy1) from here and its end at (dx2, dy2) from
   that, which it moves to: drawarc. One with either vector 0 is not
   drawn. *)
PROCEDURE DrawArc(dx1, dy1, dx2, dy2: INTEGER; c: CHAR);
BEGIN
  IF ((dx1 # 0) OR (dy1 # 0)) & ((dx2 # 0) OR (dy2 # 0)) THEN
    Num(C.hpos); Num(C.vpos); Num(dx1); Num(dy1); Num(dx2); Num(dy2);
    Out.Char(tf, "D"); Out.Char(tf, c); Out.Ln(tf)
  END;
  C.hpos := C.Sum(C.Sum(C.hpos, dx1), dx2); C.vpos := C.Sum(C.Sum(C.vpos, dy1), dy2);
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
    x[0] := C.hpos; x[1] := C.hpos; y[0] := C.vpos; y[1] := C.vpos;
    FOR i := 1 TO n - 2 DO
      x[i + 1] := C.Sum(x[i + 1], x[i]); y[i + 1] := C.Sum(y[i + 1], y[i])
    END;
    x[n] := x[n - 1]; y[n] := y[n - 1];
    IF flag # 1 THEN lo := 0; hi := n - 1 ELSE lo := 1; hi := n - 2 END;
    FOR i := lo TO hi - 1 DO
      Num(x[i]); Num(y[i]); Num(x[i + 1]); Num(y[i + 1]); Num(x[i + 2]);
      Out.Int(tf, y[i + 2]); Out.String(tf, " Ds"); Out.Ln(tf)
    END;
    C.hpos := x[n]; C.vpos := y[n];
    IF n < Max THEN EXIT END
  END;
  ResetPos
END DrawSpline;

(* A filled polygon, from here through the steps v[0 .. nv-1], in x, y
   pairs, which leaves the position at its last point: conv's DP *)
PROCEDURE DrawPolygon(v-: ARRAY OF INTEGER; nv: LONGINT);
  VAR i: LONGINT;
BEGIN
  Out.String(tf, "newpath "); Num(C.hpos); Out.Int(tf, C.vpos);
  Out.String(tf, " neg moveto"); Out.Ln(tf);
  i := 0;
  WHILE i + 1 < nv DO
    C.hpos := C.Sum(C.hpos, v[i]); C.vpos := C.Sum(C.vpos, v[i + 1]);
    Num(C.hpos); Out.Int(tf, C.vpos); Out.String(tf, " neg lineto"); Out.Ln(tf);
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
  IF (C.size # lastsize) OR (C.size = FractSize) & (C.fractsize # lastfractsize)
      OR (C.horscale # lasthorscale) THEN
    C.subfont := 0; TSf(FALSE)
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
  | "t": C.hpos := C.Sum(C.hpos, c.v[0])  (* the thickness is ignored *)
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
    Num(C.hpos); Out.Int(tf, C.vpos); Out.String(tf, " m"); Out.Ln(tf);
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
      C.Fail(FALSE)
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
    XyMove(C.hpos, C.vpos);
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
        RoffDiag.String("missing background color in SetColor"); C.Fail(FALSE)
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

(* Pictures: pictures.c and ps_include.c, read by DpostPicture. A
   picture is a PostScript file, put on the page by x X PI (or
   PictureInclusion) between the procedures of ps_include.ps, in the
   resources; a PDF or SVG one is made EPS first, by DpostConvert. *)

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

(* What a picture's comments need: its fonts in %%DocumentFonts, its
   resources in %%DocumentNeededResources, and its language level *)
PROCEDURE (l: PicListener) Font*(name: S.String);
BEGIN DocumentFont(name)
END Font;

PROCEDURE (l: PicListener) Resource*(r-: ARRAY OF CHAR);
BEGIN NeedResource("", r)
END Resource;

PROCEDURE (l: PicListener) Level*(n: INTEGER);
BEGIN
  IF n > languageLevel THEN languageLevel := n END
END Level;

(* Puts sp's picture on the page, with the procedures of ps_include.ps:
   ps_include *)
PROCEDURE PsInclude(VAR sp: Pic.Spec);
  VAR path: S.String; lay: Pic.Layout;
BEGIN
  path := S.Concat(RoffData.pstDir^, "/ps_include.ps");
  (* the C takes the procedures to be in the resources once tried,
     even on a page not printed, so that with -o a later picture used
     them undefined; here only on a page printed, as GetGlobal (PLAN.md,
     Phase 6.3, chunk 5, #2b) *)
  GetGlobal(path^, gotinclude);
  Pic.Scan(sp, picListener, lay);
  Out.String(tf, "_ps_include_head"); Out.Ln(tf);
  Var("llx", lay.llx); Var("lly", lay.lly);
  Var("urx", lay.urx); Var("ury", lay.ury);
  Var("w", Bool(sp.whiteout)); Var("o", Bool(sp.outline));
  Var("s", Bool(sp.scaleboth));
  Var("cx", sp.cx); Var("cy", sp.cy); Var("sx", sp.sx); Var("sy", sp.sy);
  Var("ax", sp.ax); Var("ay", sp.ay); Var("rot", sp.rot);
  Out.String(tf, "_ps_include_setup"); Out.Ln(tf);
  Pic.Copy(tf, sp, lay);
  Out.String(tf, "_ps_include_tail"); Out.Ln(tf)
END PsInclude;

(* Warns of picture sp, why, and that it is passed over *)
PROCEDURE PassOver(VAR sp: Pic.Spec; why-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String("picture "); RoffDiag.String(sp.name^);
  RoffDiag.Char(" "); RoffDiag.String(why); RoffDiag.String(": passed over");
  C.Fail(FALSE)
END PassOver;

(* x X PI or PictureInclusion: picture. A PDF or SVG picture is made
   EPS first (DpostConvert), and a JPEG or PNG one passed over, where
   the C copies each in as it is, breaking the page (PLAN.md, Phase
   16.4, chunk 6, part 4, #1a, #2a, #5b); on a page not printed none
   is looked at, as the C reads none. *)
PROCEDURE PictureInclusion(text-: ARRAY OF CHAR);
  VAR sp: Pic.Spec; kind: INTEGER; why: ARRAY 256 OF CHAR;
BEGIN
  IF ~picflag THEN RETURN END;
  EndText;
  IF ~Pic.Parse(text, sp) THEN RETURN END;
  IF tf = body THEN
    kind := Pic.Kind(sp);
    IF kind = Pic.KindJPEG THEN PassOver(sp, "is JPEG, which dpost can't place"); RETURN
    ELSIF kind = Pic.KindPNG THEN PassOver(sp, "is PNG, which dpost can't place"); RETURN
    ELSIF (kind = Pic.KindPDF) OR (kind = Pic.KindSVG) THEN
      IF ~Convert.Make(sp, kind, why) THEN PassOver(sp, why); RETURN END
    END
  END;
  Out.String(tf, "save mark"); Out.Ln(tf);
  Out.String(tf, "[ /NamespacePush pdfmark"); Out.Ln(tf);
  PsInclude(sp);
  Out.String(tf, "[ /NamespacePop pdfmark"); Out.Ln(tf);
  Out.String(tf, "cleartomark restore"); Out.Ln(tf);
  XyMove(C.hpos, C.vpos);
  TSf(TRUE)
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
  IF (i = 0) OR C.Prefix(name, "prologue") THEN prologue := path
  ELSIF C.Prefix(name, "draw") THEN drawfile := path
  ELSIF C.Prefix(name, "color") THEN colorfile := path
  ELSIF C.Prefix(name, "form") THEN formfile := path
  ELSIF C.Prefix(name, "baseline") THEN baselinefile := path
  ELSIF C.Prefix(name, "cutmarks") THEN cutmarksfile := path
  END
END SetPaths;

(* -A and -J: the accounting file, appended to *)
PROCEDURE OpenAccounting(path: S.String);
  VAR fd: LONGINT; err: UnixErrors.Error;
BEGIN
  IF UnixFiles.OpenWrite(path^, {UnixFiles.create, UnixFiles.append}, 1B6H,
      fd, err) THEN
    IF acct >= 0 THEN UnixFiles.Close(acct) END;
    acct := fd
  ELSE
    C.Fatal("can't open accounting file ", path^)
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
      C.aspect := C.Atof(arg^);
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
      C.mag := C.Atof(arg^);
      Out.String(body, "/magnification "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "n":
      formsperpage := S.Atoi(arg^, 0);
      Out.String(body, "%%FormsPerPage: "); Out.String(body, arg^);
      Out.Ln(body);
      Out.String(body, "/formsperpage "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "o": C.OutList(arg^)
    | "p":
      C.landscape := arg[0] = "l";
      IF arg[0] = "l" THEN Out.String(body, "/landscape true def")
      ELSE Out.String(body, "/landscape false def")
      END;
      Out.Ln(body)
    | "t":
    | "w":
      Out.String(body, "/linewidth "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "x":
      C.xoff := C.Atof(arg^);
      Out.String(body, "/xoffset "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "y":
      C.yoff := C.Atof(arg^);
      Out.String(body, "/yoffset "); Out.String(body, arg^);
      Out.String(body, " def"); Out.Ln(body)
    | "A", "J": OpenAccounting(arg)
    | "C":
      IF ~Out.CopyFile(arg^, body) THEN C.Fatal("can't read ", arg^) END
    | "F": fontdir := arg
    | "H": hostfontdir := arg
    | "L": SetPaths(arg^)
    | "M": C.SetMarks(arg^)
    | "O": picflag := FALSE
    | "P": Out.String(body, arg^); Out.Ln(body)
    | "R":
      IF ~Request.Save(arg^) THEN
        RoffDiag.Begin; RoffDiag.String("too many requests - ignoring ");
        RoffDiag.String(arg^); C.Fail(FALSE)
      END
    | "S":
      pointslop := SHORT(C.Atof(arg^));
      IF pointslop < 0 THEN pointslop := 0 END;
      sflag := TRUE
    | "T": C.realdev := arg; C.realIsDev := FALSE
    | "D": tf := body
    | "I": C.ignore := TRUE
    | "?":
      (* getopt has said what; error(FATAL, "") says nothing more *)
      IF ~C.ignore THEN RoffDiag.Exit(1) END
    END
  END;
  IF C.marks # {} THEN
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
  Out.String(body, "/resolution "); Out.Int(body, C.res);
  Out.String(body, " def"); Out.Ln(body);
  Out.String(body, "setup"); Out.Ln(body);
  Out.Int(body, encoding); Out.String(body, " setdecoding"); Out.Ln(body);
  IF formsperpage > 1 THEN
    IF ~Out.CopyFile(formfile^, body) THEN C.Fatal("can't read ", formfile^)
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
  dir := S.Concat3(fontdir^, "/dev", C.devname^);
  path := S.Concat(dir^, "/FONTMAP");
  IF ~RoffFontMap.Read(path^, F.fontmap) THEN RoffDiag.Exit(1) END;
  path := S.Concat(dir^, "/DESC");
  F.dev := RoffDev.ReadDesc(path^);
  IF F.dev = NIL THEN
    C.Fatal("can't open tables for ", path^);
    RoffDiag.Exit(1)  (* even with -I: there is no device to go on with *)
  END;
  F.nfonts := 0;  (* set by x font, in t_fp *)
  C.nsizes := F.dev.nsizes; C.pstab := F.dev.sizes; C.unitwidth := F.dev.unitwidth
END FontInit;

(* x init: t_init *)
PROCEDURE TInit;
BEGIN
  EndText;
  IF ~initialized THEN
    FontInit;
    F.gotspecial := FALSE; F.gotregular := FALSE;
    widthfac := C.res / F.dev.res;
    IF F.dev.afmfonts & ~sflag THEN pointslop := 0 END;
    IF ~eflag THEN encoding := F.dev.encoding; realencoding := encoding END;
    IF encoding = 5 THEN
      IF languageLevel < 2 THEN languageLevel := 2 END;
      INC(binary)
    END;
    slop := C.Trunc(LONG(pointslop * C.res) / Points + 0.5);
    rvslop := C.Trunc(C.res * 0.025D0);
    Setup;
    initialized := TRUE
  END;
  C.hpos := 0; C.vpos := 0;
  SetSize(C.TSize(10), 0);
  Reset
END TInit;

(* Ends the page, and begins page pg, the next, or none if pg is -1:
   t_page. The first ends a page that went nowhere. *)
PROCEDURE TPage(pg: INTEGER);
BEGIN
  IF tf = body THEN INC(C.printed) END;
  EndText;
  Out.String(tf, "_marks"); Out.Ln(tf);
  Out.String(tf, "cleartomark"); Out.Ln(tf);
  Out.String(tf, "showpage"); Out.Ln(tf);
  Out.String(tf, "restore"); Out.Ln(tf);
  Out.String(tf, "%%EndPage: "); Out.Int(tf, lastpg); Out.Char(tf, " ");
  Out.Int(tf, C.printed); Out.Ln(tf);
  Redirect(pg);
  Out.String(tf, "%%Page: "); Out.Int(tf, pg); Out.Char(tf, " ");
  Out.Int(tf, C.printed + 1); Out.Ln(tf);
  Out.String(tf, "save"); Out.Ln(tf);
  Out.String(tf, "mark"); Out.Ln(tf);
  Request.Write(C.printed + 1, tf);
  Out.Int(tf, C.printed + 1); Out.String(tf, " pagesetup"); Out.Ln(tf);
  SetColor;
  lastpg := pg;
  C.hpos := 0; C.vpos := 0;
  Reset;
  seenpage := TRUE
END TPage;

(* The trailer, at the pages' end: done *)
PROCEDURE Done;
BEGIN
  C.MarksUnplaced;
  Out.String(body, "%%Trailer"); Out.Ln(body);
  Out.String(body, "done"); Out.Ln(body)
END Done;

(* The writer of PostScript, DpostCore's commands done as dpost does them *)

PROCEDURE (w: PsWriter) Start*; BEGIN Redirect(-1) END Start;
PROCEDURE (w: PsWriter) Char*(c: INTEGER);
BEGIN
  IF ~Put1(c) THEN C.NoFontCode(c) END
END Char;
PROCEDURE (w: PsWriter) CharName*(name-: ARRAY OF CHAR); BEGIN Put1s(name) END CharName;

PROCEDURE (w: PsWriter) Number*(n: INTEGER);
BEGIN
  EndText; Oput(n); EndText
END Number;

PROCEDURE (w: PsWriter) Draw*(VAR c: D.Command); BEGIN Draw(c) END Draw;
PROCEDURE (w: PsWriter) Size*(n: INTEGER; f: REAL); BEGIN SetSize(n, f) END Size;
PROCEDURE (w: PsWriter) Font*(s-: ARRAY OF CHAR); BEGIN SetFont(TFont(s)) END Font;
PROCEDURE (w: PsWriter) Page*(pg: INTEGER); BEGIN TPage(pg) END Page;
PROCEDURE (w: PsWriter) Init*; BEGIN TInit END Init;
PROCEDURE (w: PsWriter) Trailer*; BEGIN EndText END Trailer;
PROCEDURE (w: PsWriter) Height*(n: INTEGER; f: REAL); BEGIN TCharht(n, f) END Height;
PROCEDURE (w: PsWriter) Slant*(n: INTEGER); BEGIN TSlant(n) END Slant;
PROCEDURE (w: PsWriter) Track*(text-: ARRAY OF CHAR); BEGIN TTrack(text) END Track;

PROCEDURE (w: PsWriter) Sync*;
BEGIN
  IF tracked # 0 THEN tracked := -1 END;
  C.subfont := 0; TSf(TRUE); XyMove(C.hpos, C.vpos)
END Sync;

PROCEDURE (w: PsWriter) PSSetup*(text-: ARRAY OF CHAR); BEGIN Out.String(gf, text) END PSSetup;

PROCEDURE (w: PsWriter) PostScript*(text-: ARRAY OF CHAR);
BEGIN
  EndText; Out.String(tf, text)
END PostScript;

PROCEDURE (w: PsWriter) SupplyFont*(text-: ARRAY OF CHAR); BEGIN Supply.Add(text) END SupplyFont;

PROCEDURE (w: PsWriter) BeginPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN
  BeginPath(text, object)
END BeginPath;

PROCEDURE (w: PsWriter) DrawPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN
  DrawPath(text, object)
END DrawPath;

PROCEDURE (w: PsWriter) NewBaseline*(text-: ARRAY OF CHAR); BEGIN NewBaseline(text) END NewBaseline;
PROCEDURE (w: PsWriter) DrawText*(text-: ARRAY OF CHAR); BEGIN DrawText(text) END DrawText;
PROCEDURE (w: PsWriter) SetText*(text-: ARRAY OF CHAR); BEGIN SetText(text) END SetText;

PROCEDURE (w: PsWriter) SetColor*(text-: ARRAY OF CHAR);
BEGIN
  NewColor(text); SetColor
END SetColor;

PROCEDURE (w: PsWriter) PdfMark*(text-: ARRAY OF CHAR); BEGIN TPdfMark(text) END PdfMark;
PROCEDURE (w: PsWriter) Anchor*(text-: ARRAY OF CHAR); BEGIN TAnchor(text) END Anchor;
PROCEDURE (w: PsWriter) Link*(text-: ARRAY OF CHAR); BEGIN TLink(text) END Link;
PROCEDURE (w: PsWriter) ULink*(text-: ARRAY OF CHAR); BEGIN TULink(text) END ULink;
(* the pages are written as they come, so none can be moved: passed over,
   as the C passes over any x X it doesn't know *)
PROCEDURE (w: PsWriter) Gropdf*(text-: ARRAY OF CHAR); END Gropdf;
PROCEDURE (w: PsWriter) Picture*(text-: ARRAY OF CHAR); BEGIN PictureInclusion(text) END Picture;

PROCEDURE (w: PsWriter) InlinePicture*(VAR c: D.Command);
BEGIN
  Pic.Inline(c)
END InlinePicture;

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
PROCEDURE PdfBox(name-: ARRAY OF CHAR; VAR b: C.Box; perpage: BOOLEAN);
BEGIN
  IF C.Set IN b.flag THEN
    Out.String(gf, "/_"); Out.String(gf, name); Out.String(gf, " [");
    G(gf, b.val[0] * 72.0D0 / C.res); Out.Char(gf, " ");
    G(gf, C.PageLength() - C.Sum(b.val[1], b.val[3]) * 72.0D0 / C.res); Out.Char(gf, " ");
    G(gf, C.Sum(b.val[0], b.val[2]) * 72.0D0 / C.res); Out.Char(gf, " ");
    G(gf, C.PageLength() - b.val[1] * 72.0D0 / C.res); Out.String(gf, "] def");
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
  IF C.mediasize.flag # {} THEN
    x := C.mediasize.val[2] * 72.0D0 / C.res; y := C.mediasize.val[3] * 72.0D0 / C.res
  END;
  Line("%!PS-Adobe-3.0");
  RoffOut.String("%%Creator: "); Line(Creator);
  RoffOut.String("%%CreationDate: ");
  IF ~Date.Get(d, msg) THEN
    (* as grops: after "%%CreationDate: " *)
    C.Fatal("$SOURCE_DATE_EPOCH: ", msg^);
    Date.Now(d)
  END;
  Date.Ctime(d, text); Line(text);
  IF languageLevel > 1 THEN
    RoffOut.String("%%LanguageLevel: "); RoffOut.Int(languageLevel);
    RoffOut.Ln
  END;
  IF binary > 0 THEN Line("%%DocumentData: Binary") END;
  IF docfonts > 0 THEN Out.Write(df); RoffOut.Ln END;
  RoffOut.String("%%Pages: "); RoffOut.Int(C.printed); RoffOut.Ln;
  IF C.Media IN C.mediasize.flag THEN
    RoffOut.String("%%DocumentMedia: x"); OutG(x); RoffOut.String("y"); OutG(y);
    RoffOut.Char(" "); OutG(x); RoffOut.Char(" "); OutG(y); Line(" 0 () ()")
  END;
  Out.Write(nf); Out.Write(sf);
  Line("%%EndComments");

  Line("%%BeginProlog");
  s := Out.New();
  IF Out.CopyFile(prologue^, s) THEN Out.Write(s)
  ELSE C.Fatal("can't read ", prologue^)
  END;
  Out.Write(rf);
  Line("%%EndProlog");

  Line("%%BeginSetup");
  Date.Pdf(d, text);
  RoffOut.String("[ /CreationDate "); Line(text);
  RoffOut.String("  /Creator ("); RoffOut.String(Creator); Line(")");
  IF C.author # NIL THEN RoffOut.String("  /Author "); Line(C.author^) END;
  IF C.title # NIL THEN RoffOut.String("  /Title "); Line(C.title^) END;
  IF C.subject # NIL THEN RoffOut.String("  /Subject "); Line(C.subject^) END;
  IF C.keywords # NIL THEN RoffOut.String("  /Keywords "); Line(C.keywords^) END;
  Line("/DOCINFO pdfmark");
  IF C.nbookmarks > 0 THEN
    C.OrderBookmarks;
    FOR i := 0 TO C.nbookmarks - 1 DO
      RoffOut.String("[ /Title "); Line(C.bookmarks[i].Title^);
      IF C.bookmarks[i].count # 0 THEN
        RoffOut.String("  /Count ");
        IF C.bookmarks[i].closed THEN RoffOut.Int(-C.bookmarks[i].count)
        ELSE RoffOut.Int(C.bookmarks[i].count)
        END;
        RoffOut.Ln
      END;
      RoffOut.String("  /Dest /Bookmark$"); RoffOut.Int(i); RoffOut.Ln;
      Line("/OUT pdfmark")
    END
  END;
  Line("/_custompagesetup {");
  PdfBox("TrimBox", C.trimat, TRUE);
  PdfBox("BleedBox", C.bleedat, TRUE);
  PdfBox("CropBox", C.cropat, FALSE);
  Out.Write(pf);
  Line("} def");
  Line("/_marks {");
  IF C.MarkCut IN C.marks THEN Line("_cutmarks") END;
  IF C.MarkReg IN C.marks THEN Line("_regmarks") END;
  IF C.MarkStar IN C.marks THEN Line("_startargets") END;
  IF C.MarkCol IN C.marks THEN Line("_colorbars") END;
  Line("} def");
  Out.Write(gf);
  IF C.mediasize.flag # {} THEN
    RoffOut.String("/pagebbox [0 0 "); OutG(x); RoffOut.Char(" "); OutG(y);
    Line("] def");
    Line("userdict /gotpagebbox true put");
    IF C.Media IN C.mediasize.flag THEN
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
    PutString(s, i, " print "); PutInt(s, i, C.printed); s[i] := 0AX; INC(i);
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
  C.Fatal(msg, "")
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
  Pic.Reset; NEW(picListener);
  gotinclude := FALSE;
  dir := RoffData.pstDir;
  prologue := S.Concat(dir^, "/dpost.ps");
  colorfile := S.Concat(dir^, "/color.ps");
  drawfile := S.Concat(dir^, "/draw.ps");
  cutmarksfile := S.Concat(dir^, "/cutmarks.ps");
  formfile := S.Concat(dir^, "/forms.ps");
  baselinefile := S.Concat(dir^, "/baseline.ps");
  fontdir := RoffData.fontDir; hostfontdir := NIL;
  formsperpage := 1; copies := 1; encoding := 0; realencoding := 0;
  languageLevel := 0; binary := 0; lastpg := 0;
  slop := 0; rvslop := 0; pointslop := Slop; widthfac := 0;
  eflag := FALSE; sflag := FALSE; picflag := TRUE;
  initialized := FALSE; seenpage := FALSE;
  gotdraw := FALSE; gotbaseline := FALSE; gotcolor := FALSE; inpath := FALSE;
  color := DefaultColor; wantcolor := FALSE;
  acct := -1;
  lastx := -1; lastw := 0; lastfractsize := -1; lasthorscale := 1;
  textcount := 0; charcount := 0; stringstart := 0;
  laststrstart := MIN(INTEGER); lastend := 0;
  lastAdded := 0X; put1sIndex := 0; lastc := 0; downloaded := NIL;
  NEW(strings, 2000); strptr := 0; spacecount := 0;
  track := 0; lasttrack := 0; tracked := 0;
  FOR i := 0 TO MaxInternal DO seenfonts[i] := FALSE END;
  df := Out.New(); docfonts := 0; docpos := 0; nfcount := 0; docnames := NIL;
  F.fatal := FontFatal; F.mounted := Mounted;
  Supply.rf := rf; Supply.sf := sf; Supply.fatal := FontFatal;
  Supply.need := NeedResource;
  NEW(writer); C.writer := writer;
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
  C.Arguments(p);
  Done;
  Header;
  Account;
  RoffDiag.Exit(0)
END dpost.
