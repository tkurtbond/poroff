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
   the exit status. The text, fonts and motions (chunk 2), the
   encodings (3), SupplyFont (4), drawing, color and the other x X
   commands (Phase 6.3) are read and, for now, passed over.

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
     copies the device from a null pointer.
   - With -I, an unknown character is passed over after its message,
     where the C writes the trailer there and goes on (#2b).
   - As RoffDitroff reads them (Phase 6.1), a number that isn't there
     is an error, and lines are counted as they are. *)

IMPORT UnixErrors, UnixFiles, RoffArgs, RoffData, RoffDev, RoffDiag,
  RoffFontMap, RoffInput, RoffOut, D := RoffDitroff, Getopt := RoffGetopt,
  Date := DpostDate, Out := DpostOut, Request := DpostRequest,
  S := RoffStrings;

CONST
  Creator = "poroff dpost (from Heirloom Documentation Tools dpost 8.77)";
  OptNames = "a:c:e:m:n:o:p:tw:x:y:A:C:J:F:H:L:M:OP:R:S:T:DI";
  MaxEncoding = 5;
  Slop = 0.2;  (* the horizontal error accepted, in points *)
  Points = 72.3;
  DevSize = 20;  (* devname[], with its 0X *)

  (* -M's marks: Mflag *)
  Cut = 0; Star = 1; Reg = 2; Col = 3;

TYPE
  Pairs = POINTER TO ARRAY OF INTEGER;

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
  pointslop, widthfac: LONGREAL;
  eflag, sflag, ignore, picflag, initialized, seenpage: BOOLEAN;
  marks: SET;
  lineno: LONGINT;
  acct: LONGINT;  (* the accounting file, or -1 *)
  dev: RoffDev.Device;
  fontmap: RoffFontMap.Map;

  (* -o's ranges, olist[0 .. nolist-1], first and last of each *)
  olist: Pairs;
  nolist: INTEGER;

  (* where the next text goes, and what the printer has: reset *)
  hpos, vpos, lastx, lasty, savey, lastfont, lastsubfont, lastsize: INTEGER;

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
  lastfont := -1; lastsubfont := -1; lastsize := -1
END Reset;

(* Writes the text gathered, if any: endtext. Text is chunk 2's. *)
PROCEDURE EndText;
END EndText;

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
      pointslop := Atof(arg^);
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
  IF ~RoffFontMap.Read(path^, fontmap) THEN RoffDiag.Exit(1) END;
  path := S.Concat(dir^, "/DESC");
  dev := RoffDev.ReadDesc(path^);
  IF dev = NIL THEN
    Fatal("can't open tables for ", path^);
    RoffDiag.Exit(1)  (* even with -I: there is no device to go on with *)
  END
END FontInit;

(* x init: t_init *)
PROCEDURE TInit;
BEGIN
  EndText;
  IF ~initialized THEN
    FontInit;
    widthfac := res / dev.res;
    IF dev.afmfonts & ~sflag THEN pointslop := 0 END;
    IF ~eflag THEN encoding := dev.encoding; realencoding := encoding END;
    IF encoding = 5 THEN
      IF languageLevel < 2 THEN languageLevel := 2 END;
      INC(binary)
    END;
    slop := Trunc(pointslop * res / Points + 0.5);
    rvslop := Trunc(res * 0.025);
    Setup;
    initialized := TRUE
  END;
  hpos := 0; vpos := 0;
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
    devname := c.arg;
    (* getdevmap: chunk 2 *)
    IF (dev # NIL) & dev.afmfonts OR (devname[0] = "p") & (devname[1] = "s")
    THEN
      realIsDev := TRUE
    ELSIF ~realIsDev THEN
      devname := DevName(realdev^)
    END
  | "t": EndText  (* t_trailer *)
  | "r": res := c.n
  | "X":
    IF S.Equal(c.arg^, "PSSetup") THEN Out.String(gf, c.text^)
    ELSIF S.Equal(c.arg^, "PS") OR S.Equal(c.arg^, "PostScript") THEN
      EndText; Out.String(tf, c.text^)
    END
  ELSE
    (* x pause and x stop do nothing; x font, x Height and x Slant are
       chunk 2's *)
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
    | "p": TPage(c.n)
    | "x": DevCntrl(c)
    ELSE
      (* text, motion, fonts and drawing: chunk 2 and Phase 6.3 *)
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
  (* %%DocumentFonts: chunk 2 *)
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

PROCEDURE Init;
  VAR dir: S.String;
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
  marks := {}; lineno := 0; acct := -1; dev := NIL; fontmap := NIL;
  NEW(olist, 16); nolist := 0;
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
  Arguments(p);
  Done;
  Header;
  Account;
  RoffDiag.Exit(0)
END dpost.
