MODULE TroffTerminal;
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
(*	from OpenSolaris "n6.c	1.12	05/06/08 SMI"	*)
(*	from OpenSolaris "n10.c	1.15	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n6.c	1.51 (gritter) 6/19/11
 * Sccsid @(#)n10.c	1.33 (gritter) 12/25/06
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
(* TroffTerminal: nroff's device, a terminal or printer driven by a
   table (TroffTerm), where every character is a whole number of
   character cells wide, there is one size, and fonts are only names.
   From heirloom-doctools' troff/nroff.d/n6.c (width, setch, setabs,
   tr2un, findft, mchbits, setps, setht, setslant, caseft, setfont,
   setwd, casefp, casefps, casebd, casevs, setuc0, discard, setanchor,
   setlink, setulink, casedummy and the empty requests) and n10.c
   (ptinit's settings after the table is read, specnames), CDDL, as
   this module is. n6.c's mot, sethl, makem and xlss are
   TroffEscapes', which does them nroff's way under TroffNum.nroff.

   From n10.c too: the output (ptout, ptout1, plot, move, ptlead,
   dostop, newpage, pttrailer, twdone) and caseutf8conv. *)

IMPORT RoffCtype, RoffDiag, RoffOut, S := RoffStrings, UnixFiles, UnixErrors,
  O := TroffOut, Fi := TroffFill, C := TroffChars, I := TroffInput,
  Ma := TroffMacros, N := TroffNum, R := TroffRegs, E := TroffEnv,
  Es := TroffEscapes, T := TroffMain, Cond := TroffCond,
  Msg := TroffMsg, CT := TroffCharTab, FT := TroffFontTab,
  Dev := TroffDev, Term := TroffTerm, Names := TroffNames, L := TroffLine,
  UnixTerminals;

CONST
  Unit = 1000000;  (* a -Tansi color's 1, in millionths *)
  Space = 32;
  Inch = 240;  (* INCH: basic units an inch, on every terminal *)
  NFont = 10;  (* NFONT: the font positions, 0 .. NFONT *)
  Spec = Term.SpecStart;  (* _SPECCHAR_ST: the table's first name *)
  BiFont = 4;  (* BIFONT: bold italic, underlined as .ul's font is *)

TYPE
  ColorTable = POINTER TO ARRAY OF S.String;
  Tchar = C.Tchar;
  Tchars = POINTER TO ARRAY OF Tchar;
  Terminal = POINTER TO RECORD (Dev.DeviceDesc) END;
  Conv = POINTER TO RECORD  (* utf8oc's entries *)
    next: Conv;
    code: INTEGER;
    s: S.String
  END;

VAR
  t-: Term.Table;  (* the terminal's table *)
  multi-: BOOLEAN;  (* multi_locale: a character past the table's
    names is a Unicode code, as wide as wcwidth says *)
  csiWidth: ARRAY 4 OF INTEGER;  (* csi_width: cells for wcwidth's
    0 .. 3 *)
  hflg*: BOOLEAN;  (* -h: tabs for spaces in the output *)
  initbd*: INTEGER;  (* -u: initbdtab[3], 3 unless -u sets it *)
  dtab: INTEGER;  (* the tab stops' spacing, for -h *)
  esc, lead: INTEGER;  (* the motion not yet put out, across and down *)
  esct: INTEGER;  (* where across the line the output is *)
  oxfont: INTEGER;  (* the font output is in *)
  (* -Tansi (PLAN.md, Phase 17.4): what the terminal has been told to
     show, italic, bold and underline; whether the text is .cu's, as
     the output sees it (cuMode) and as the input does (inCu) *)
  oit, obd, oul, cuMode, inCu: BOOLEAN;
  (* -Tansi's colors, each the parameters of its SGR code (foreground
     and background), 0 the terminal's default; the color the terminal
     has been told, and the one the text is in *)
  colors: ColorTable;
  ncolors, ocolor, color: INTEGER;
  oline: Tchars;  (* the line being put out *)
  olinep: INTEGER;
  convs: Conv;  (* utf8oc *)
  nl, empty, bs, sp: S.String;  (* move's "\n", "", "\b" and " " *)
  ttySaved: BOOLEAN;  (* -q found standard input a terminal *)
  ttyEcho: BOOLEAN;  (* and whether it echoed then *)

(* Widths *)

(* width: j's width in basic units, a cell (t.char) for each of the
   table's characters; widthp is set to it *)
PROCEDURE Width(j: Tchar): INTEGER;
VAR i, k, n: INTEGER;
BEGIN
  IF C.IsAdjSpc(j) THEN RETURN 0 END;
  IF C.IsZbit(j) OR C.IsMot(j) THEN
    IF C.IsZbit(j) OR C.IsVMot(j) THEN RETURN 0 END;
    k := C.AbsMot(j);
    IF C.IsNMot(j) THEN k := -k END;
    RETURN k
  END;
  i := C.Cbits(j);
  IF C.IsXFunc(j, C.Char) THEN
    (* a .char's character: the width it was set at; widthp is left *)
    n := CT.Index(j);
    IF n < 0 THEN RETURN 0 END;
    RETURN CT.charout[n].width
  END;
  IF i < Space THEN
    IF i = 8 THEN RETURN -FT.widthp
    ELSIF i = C.Presc THEN i := Ma.eschar
    ELSIF C.IsControl(i) THEN RETURN 0
    END
  END;
  IF i = E.env.ohc THEN RETURN 0 END;
  IF multi & (i >= FT.nchtab + Spec) THEN
    i := RoffCtype.Width(i - FT.nchtab - Spec);
    IF (i < 0) OR (i >= LEN(csiWidth)) THEN i := 0 END;
    k := t.char * csiWidth[i]
  ELSE
    IF i < LEN(FT.trtab^) THEN i := FT.trtab[i] END;
    IF i < Space THEN RETURN 0 END;
    (* The C reads t.width past its end for a code past the table
       (NROFFCHARS); here such a character is 0 wide (decision 11). *)
    IF i < LEN(t.width^) THEN k := t.width[i] * t.char ELSE k := 0 END
  END;
  FT.widthp := k;
  RETURN k
END Width;

(* mchbits: chbits from the font alone, and the spaces a character
   space wide *)
PROCEDURE Mchbits;
BEGIN
  E.env.chbits := C.SetFbits(0, E.env.font);
  E.env.sps := Width(C.SetCbits(E.env.chbits, Space));
  E.env.ses := E.env.sps
END Mchbits;

(* Characters *)

(* chbits on the character c *)
PROCEDURE WithBits(c: INTEGER): Tchar;
BEGIN
  RETURN C.SetCbits(E.env.chbits, c)
END WithBits;

(* setuc0: the character of Unicode code n, \[uXXXX] and UTF-8 text:
   past the table's names if not ASCII. The C ors chbits into an int
   there, which drops its font (it is above bit 32), so that \fBé\fP
   isn't bold; here it has its font, as in groff: the user's choice #4b
   (PLAN.md, Phase 9.1, chunk 3). *)
PROCEDURE SetUc0(n: INTEGER): Tchar;
VAR k: INTEGER;
BEGIN
  IF (n < 0) OR (n >= 128) THEN
    k := n + FT.nchtab + Spec;
    (* The C grows the tables only to k, so that k itself is past
       them when k is NCHARS; here they hold k (decision 11). *)
    IF k >= FT.nchars THEN FT.MoreChars(k + 1) END;
    RETURN WithBits(k)
  END;
  RETURN WithBits(n)
END SetUc0;

PROCEDURE IsDigit(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c >= "0") & (c <= "9")
END IsDigit;

PROCEDURE IsHex(c: CHAR): BOOLEAN;
BEGIN
  RETURN IsDigit(c) OR (c >= "a") & (c <= "f") OR (c >= "A") & (c <= "F")
END IsHex;

PROCEDURE Hex(c: CHAR): INTEGER;
BEGIN
  IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
  RETURN ORD(CAP(c)) - ORD("A") + 10
END Hex;

(* s[from] up to s[to - 1] are hex digits *)
PROCEDURE AllHex(s: ARRAY OF CHAR; from, to: INTEGER): BOOLEAN;
BEGIN
  WHILE (from < to) & IsHex(s[from]) DO INC(from) END;
  RETURN from = to
END AllHex;

(* a missing glyph, warned of once for each name (the user's #4a,
   PLAN.md, Phase 17.12) *)
PROCEDURE Missing(delim: INTEGER; name-: ARRAY OF CHAR; bracket: BOOLEAN);
BEGIN
  IF Msg.Warns(Msg.WarnChar) & Msg.Once(name) THEN
    Msg.Begin; RoffDiag.String("missing glyph \");
    IF delim # 0 THEN RoffDiag.Char(CHR(delim)) END;
    RoffDiag.String(name);
    IF bracket THEN RoffDiag.Char("]") END;
    Msg.End
  END
END Missing;

(* setch: \(xx, \[name] (delim "[") and \C'name' (delim "C"): the
   table's character, or 0 for none. \C'x' and \[x] give the character
   x itself, and \C'xy' is \(xy. A name over 39 characters is cut
   there. getach gives nothing above 7FH, so the name's characters are
   as read. The user's choices (PLAN.md, Phase 9.1, chunk 3), as groff
   does: \[], which the C reads as \( is, taking the two characters
   after it, is a missing glyph and reads nothing (#1b); \[name with no
   ], which the C takes without a word when the name is one or two
   characters, warns of the missing delimiter (#2b); and \C'x', \[x]
   and \[charNNN], which the C gives with no font, have the font now
   (#4b). *)
PROCEDURE SetCh(delim: INTEGER): Tchar;
VAR temp: ARRAY 40 OF CHAR; s, j, l, n: INTEGER;
BEGIN
  s := 0;
  IF delim = ORD("C") THEN
    REPEAT
      j := I.Getach();
      IF s < LEN(temp) - 1 THEN temp[s] := CHR(j); INC(s) END
    UNTIL (j = 0) OR (s # 1) & (j = ORD(temp[0]));
    IF s = 3 THEN RETURN WithBits(ORD(temp[1]))
    ELSIF s = 4 THEN temp[0] := temp[1]; temp[1] := temp[2]; s := 2
    ELSE
      temp[s] := 0X;
      IF j # ORD(temp[0]) THEN I.NoDelim(ORD(temp[0]))
      ELSE Missing(ORD("C"), temp, FALSE)
      END;
      RETURN 0
    END
  ELSE
    j := 1;
    IF delim = ORD("[") THEN j := I.Getach() END;
    IF (delim = ORD("[")) & (j = ORD("]")) THEN
      Missing(ORD("["), "", TRUE); RETURN 0
    ELSIF delim = ORD("[") THEN
      temp[0] := CHR(j); s := 1;
      LOOP
        j := I.Getach();
        IF (j = ORD("]")) OR (j = 0) THEN EXIT END;
        IF s < LEN(temp) - 1 THEN temp[s] := CHR(j); INC(s) END
      END;
      IF j # ORD("]") THEN I.NoDelim(ORD("]")) END;
      IF s = 1 THEN RETURN WithBits(ORD(temp[0]))
      ELSIF s # 2 THEN
        temp[s] := 0X;
        IF j = ORD("]") THEN
          l := s;
          (* the C reads these only under gemu, \[uXXXX] with four hex
             digits; here always, with four to six, as groff does: the
             user's choice #2b (PLAN.md, Phase 9.1, chunk 5) *)
          IF (l >= 5) & (l <= 7) & (temp[0] = "u") & AllHex(temp, 1, l) THEN
            n := 0;
            FOR j := 1 TO l - 1 DO n := n * 16 + Hex(temp[j]) END;
            IF (n # 0) & (n <= 10FFFFH) THEN RETURN SetUc0(n) END
          ELSIF ((l = 6) OR (l = 7) & IsDigit(temp[6])) & IsDigit(temp[5])
              & IsDigit(temp[4]) & (temp[0] = "c") & (temp[1] = "h")
              & (temp[2] = "a") & (temp[3] = "r") THEN
            n := 0;
            FOR j := 4 TO l - 1 DO n := n * 10 + ORD(temp[j]) - ORD("0") END;
            IF n <= 255 THEN RETURN WithBits(n + FT.nchtab + Spec) END
          END;
          j := Term.Find(t, temp);
          IF j > 0 THEN RETURN WithBits(j) END;
          Missing(ORD("["), temp, TRUE);
          RETURN 0
        END
      END
    ELSE
      j := I.Getach();
      IF j = 0 THEN RETURN 0 END;
      temp[0] := CHR(j);
      j := I.Getach();
      IF j = 0 THEN RETURN 0 END;
      temp[1] := CHR(j); s := 2
    END
  END;
  temp[s] := 0X;
  j := Term.Find(t, temp);
  IF j > 0 THEN RETURN WithBits(j) END;
  Missing(delim, temp, FALSE);
  RETURN 0
END SetCh;

(* setabs: \N'n', the character of code n past the table's names *)
PROCEDURE SetAbs(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(0);
  c := I.Getch();
  IF N.nonumb OR (n + FT.nchtab + Spec >= FT.nchars) THEN RETURN 0 END;
  (* The C checks only the top, so a negative n is the table's names
     from the end and then other characters (\N'-5' set # on -T37).
     An error and nothing set, as troff's (TroffGlyphs) and groff's:
     the user's choice #5b (PLAN.md, Phase 9.1, chunk 3). *)
  IF n < 0 THEN
    Msg.Begin; RoffDiag.String("negative character code in \N: ");
    RoffDiag.Int(n); Msg.End;
    RETURN 0
  END;
  RETURN n + FT.nchtab + Spec
END SetAbs;

(* specnames: the characters the formatter knows by name, from the
   table; __, the first that isn't a letter or digit for underlining,
   is NROFFCHARS if the table has none *)
PROCEDURE SpecNames;
BEGIN
  FT.cHyphen := Term.Find(t, "hy"); FT.cEmdash := Term.Find(t, "em");
  FT.cEndash := 0; FT.cRule := Term.Find(t, "ru");
  FT.cMinus := Term.Find(t, "\-"); FT.cFi := Term.Find(t, "fi");
  FT.cFl := Term.Find(t, "fl"); FT.cFf := Term.Find(t, "ff");
  FT.cFfi := Term.Find(t, "Fi"); FT.cFfl := Term.Find(t, "Fl");
  FT.cAcute := Term.Find(t, "aa"); FT.cGrave := Term.Find(t, "ga");
  FT.cUnder := Term.Find(t, "ul"); FT.cRooten := Term.Find(t, "rn");
  FT.cBoxrule := Term.Find(t, "br"); FT.cLefthand := Term.Find(t, "lh");
  FT.cDagger := 0;
  FT.cIsalnum := Term.Find(t, "__");
  IF FT.cIsalnum = 0 THEN FT.cIsalnum := FT.FirstNChars END;
  Ma.minus := FT.cMinus; Ma.acute := FT.cAcute; Ma.grave := FT.cGrave;
  Ma.under := FT.cUnder
END SpecNames;

(* tr2un: the Unicode code of character i: past the table's names,
   its code; ASCII, itself; a name, 0 *)
PROCEDURE Tr2un(i: INTEGER): INTEGER;
VAR k: INTEGER;
BEGIN
  k := C.Cbits(i);
  IF k >= FT.nchtab + Spec THEN RETURN k - FT.nchtab - Spec END;
  IF k >= 128 THEN RETURN 0 END;
  RETURN k
END Tr2un;

(* Fonts *)

(* findft: the position the font named i is at, or -1, with a warning
   if required; a digit below the special font's position is that
   position. Nothing is mounted. *)
PROCEDURE FindFt(i: INTEGER; required: BOOLEAN): INTEGER;
VAR k: INTEGER; name: Names.String;
BEGIN
  k := i - ORD("0");
  IF (k >= 0) & (k <= FT.nfonts) & (k < FT.smnt) THEN RETURN k END;
  k := 0;
  LOOP
    IF (k < LEN(FT.label^)) & (FT.label[k] = i) THEN RETURN k END;
    IF k > FT.nfonts THEN
      IF required & Msg.Warns(Msg.WarnFont) THEN
        name := Names.Name(i);
        Msg.Begin; RoffDiag.String(name^);
        RoffDiag.String(": no such font"); Msg.End
      END;
      RETURN -1
    END;
    INC(k)
  END
END FindFt;

(* setfont: .ft's (request) or \f's font made the font now; P or none
   is the font before *)
PROCEDURE SetFont(request: BOOLEAN);
VAR i, j: INTEGER;
BEGIN
  IF request THEN i := I.Getrq({0, 1}) ELSE i := I.Getsn(FALSE) END;
  IF (i = 0) OR (i = ORD("P")) THEN j := E.env.font1
  ELSIF i = ORD("0") THEN RETURN
  ELSE
    j := FindFt(i, FALSE);
    IF j = -1 THEN
      IF I.xflag # 0 THEN E.env.font1 := E.env.font END;
      RETURN
    END
  END;
  E.env.font1 := E.env.font; E.env.font := j;
  Mchbits
END SetFont;

PROCEDURE SetFont0;
BEGIN
  SetFont(FALSE)
END SetFont0;

PROCEDURE CaseFt;
BEGIN
  IF I.Skip(FALSE) THEN END;
  SetFont(TRUE)
END CaseFt;

(* .if F name *)
PROCEDURE FontExists(name: INTEGER): BOOLEAN;
BEGIN
  RETURN FindFt(name, FALSE) # -1
END FontExists;

(* .fp N name: the name given to position N, 0 .. nfonts; nothing is
   read *)
PROCEDURE CaseFp;
VAR i, j: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN END;
  i := C.Cbits(I.Getch()) - ORD("0");
  IF (i < 0) OR (i > FT.nfonts) THEN RETURN END;
  IF I.Skip(TRUE) THEN RETURN END;
  j := I.Getrq({0, 1});
  IF j = 0 THEN RETURN END;
  FT.label[i] := j
END CaseFp;

(* .fps: .fp's arguments after a name, which is read and dropped *)
PROCEDURE CaseFps;
VAR c: CHAR;
BEGIN
  IF I.Skip(TRUE) THEN END;
  c := I.Getname();
  CaseFp
END CaseFps;

(* .bd F N, .bd S F N: the font's emboldening, as troff's .bd, but
   with no width to forget *)
PROCEDURE CaseBd;
VAR i, j, k: INTEGER; found: BOOLEAN;
BEGIN
  j := 0; k := 0;
  LOOP
    found := FALSE;
    IF ~I.Skip(TRUE) THEN
      i := I.Getrq({});
      IF i # 0 THEN j := FindFt(i, TRUE); found := j # -1 END
    END;
    IF ~found THEN
      IF k = 0 THEN RETURN END;
      EXIT
    END;
    IF j # FT.smnt THEN
      IF k # 0 THEN FT.sbold := j; j := k END;
      EXIT
    END;
    k := FT.smnt
  END;
  (* .bd S with no font after: the C sets bdtab[-1], before the
     table; here nothing is set (decision 11) *)
  IF j >= 0 THEN
    IF I.Skip(FALSE) THEN END;
    INC(N.noscale);
    FT.bd[j] := N.Hatoi();
    N.noscale := 0
  END
END CaseBd;

(* Sizes *)

(* casevs: .vs, in points if no unit is given, at least a line *)
PROCEDURE CaseVs;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  INC(N.vflag);
  N.dfact := Inch; N.dfactd := 72; N.res := N.vert;
  i := N.Inumb(E.env.lss);
  IF N.nonumb THEN i := E.env.lss1 END;
  IF (I.xflag # 0) & (i < 0) THEN
    IF Msg.Warns(Msg.WarnRange) THEN
      Msg.Error("negative vertical spacing ignored")
    END;
    i := E.env.lss1
  END;
  IF i < N.vert THEN i := N.vert END;
  E.env.lss1 := E.env.lss;
  E.env.lss := i
END CaseVs;

PROCEDURE IsDigitCode(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigitCode;

(* setps: \s, read as troff reads it, and the size left as it is *)
PROCEDURE SetPs;
VAR c: Tchar; i, j, k: INTEGER;
BEGIN
  INC(I.noschr);
  c := I.Getch(); i := C.Cbits(c);
  IF I.noschr # 0 THEN DEC(I.noschr) END;
  IF C.IsMot(c) & (I.xflag # 0) THEN RETURN END;
  IF IsDigitCode(i) THEN
    DEC(i, ORD("0"));
    IF (i # 0) & (i <= 3) THEN
      I.ch := I.Getch();
      IF IsDigitCode(C.Cbits(I.ch)) THEN I.ch := 0 END
    END
  ELSIF i = ORD("(") THEN
    c := I.Getch(); c := I.Getch()
  ELSIF (i = ORD("+")) OR (i = ORD("-")) THEN
    c := I.Getch(); j := C.Cbits(c);
    IF IsDigitCode(j) THEN
    ELSIF j = ORD("(") THEN
      c := I.Getch(); c := I.Getch()
    ELSIF I.xflag # 0 THEN
      IF j = ORD("[") THEN k := ORD("]") ELSE k := j END;
      c := C.SetCbits(c, k);
      j := N.Hatoi();
      IF N.nonumb THEN RETURN END;
      IF ~Es.IsSame(I.Getch(), c) THEN I.NoDelim(k) END
    END
  ELSIF I.xflag # 0 THEN
    IF i = ORD("[") THEN i := ORD("]"); c := C.SetCbits(c, i) END;
    j := N.Inumb(E.env.apts);
    IF N.nonumb THEN RETURN END;
    IF ~Es.IsSame(I.Getch(), c) THEN I.NoDelim(i) END
  END
END SetPs;

(* setht, setslant: \H'n' and \S'n', read and dropped *)
PROCEDURE SetHt(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(E.env.apts);
  c := I.Getch();
  RETURN 0
END SetHt;

PROCEDURE SetSlant(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(0);
  c := I.Getch();
  RETURN 0
END SetSlant;

(* \w *)

(* setwd: \w'...', the width of what is between the delimiters, read
   back as a number; ct, sb and st set from it. The C doesn't start sb
   at 0, so it keeps the last \w's when this one goes no lower; here
   it starts at 0, as troff's and groff's do: the user's choice #3b
   (PLAN.md, Phase 9.1, chunk 3). *)
PROCEDURE SetWd;
VAR base, wid, emsz, k: INTEGER;
  savhp, savapts, savapts1, savfont, savfont1, savpts, savpts1, savlgf: INTEGER;
  i, delim: Tchar; hp, sb, st, ct: R.Reg; num: R.Chars; measure: BOOLEAN;
BEGIN
  sb := R.Get(R.SB); st := R.Get(R.ST); ct := R.Get(R.CT);
  base := 0; sb.val := 0; st.val := 0; wid := 0; ct.val := 0;
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN END;
  delim := i;
  hp := R.Get(R.HP); savhp := hp.val; hp.val := 0;
  savapts := E.env.apts; savapts1 := E.env.apts1;
  savfont := E.env.font; savfont1 := E.env.font1;
  savpts := E.env.pts; savpts1 := E.env.pts1;
  savlgf := I.lgf; I.lgf := 0;
  LOOP
    i := I.Getch();
    IF Es.IsSame(i, delim) OR I.nlflg THEN EXIT END;
    k := Width(i);
    INC(wid, k);
    hp := R.Get(R.HP); INC(hp.val, k);
    measure := TRUE;
    IF ~C.IsMot(i) THEN emsz := (Inch * E.env.pts + 36) DIV 72
    ELSIF C.IsVMot(i) THEN
      k := C.AbsMot(i);
      IF C.IsNMot(i) THEN k := -k END;
      DEC(base, k);
      emsz := 0
    ELSE measure := FALSE
    END;
    IF measure THEN
      sb := R.Get(R.SB); st := R.Get(R.ST);
      IF base < sb.val THEN sb.val := base END;
      k := base + emsz;
      IF k > st.val THEN st.val := k END
    END
  END;
  R.Clean(num); R.PutNumber(num, wid, 0, 0);
  IF ~Es.IsSame(i, delim) THEN
    I.NoDelim(SHORT(delim MOD 100H));
    (* the newline put back after the width, as troff's (PLAN.md,
       Phase 7.5, chunk 1, #1a) *)
    IF I.nlflg THEN R.Put(num, i); I.nlflg := FALSE END
  END;
  IF num.n > 0 THEN I.Pushback(num.c^, num.n) END;
  R.SetNr("rst", 0, 0); R.SetNr("rsb", 0, 0);
  hp := R.Get(R.HP); hp.val := savhp;
  E.env.apts := savapts; E.env.apts1 := savapts1;
  E.env.font := savfont; E.env.font1 := savfont1;
  E.env.pts := savpts; E.env.pts1 := savpts1;
  I.lgf := savlgf;
  Mchbits
END SetWd;

(* \A, \T and \W, which a terminal has no use for *)

(* discard: a delimited argument read and dropped; a line's end inside
   ends it unless it was a space getach turned to nothing *)
PROCEDURE Discard;
VAR c, delim: INTEGER;
BEGIN
  delim := I.Getach();
  IF delim # 0 THEN
    LOOP
      c := I.Getach();
      IF c = 0 THEN
        IF C.Cbits(I.ch) = Space THEN I.ch := 0 ELSE EXIT END
      END;
      IF c = delim THEN EXIT END
    END
  END
END Discard;

PROCEDURE SetAnchor(): Tchar;
BEGIN
  Discard; RETURN 0
END SetAnchor;

(* setlink, setulink: \T and \W alternate, an argument on the first
   of each pair *)
PROCEDURE SetLink(): Tchar;
BEGIN
  IF E.env.linkin = 0 THEN E.env.linkin := 1 ELSE E.env.linkin := 0 END;
  IF E.env.linkin # 0 THEN Discard END;
  RETURN 0
END SetLink;

(* getch's backspace: a cell back *)
PROCEDURE Backspace(): Tchar;
BEGIN
  RETURN Es.Makem(-Width(C.SetCbits(E.env.chbits, Space)))
END Backspace;

(* N.em: an em is a cell *)
PROCEDURE Em(): INTEGER;
BEGIN
  RETURN t.em
END Em;

(* The requests nroff has but does nothing with: casedummy and the
   empty ones (casecf, casepsbb and casefchar are empty under NROFF,
   so .cf copies nothing, .psbb sets no registers, and .fchar defines
   nothing) *)
PROCEDURE Dummy;
END Dummy;

(* The registers *)

PROCEDURE RegS(VAR v: R.Value);
BEGIN v.i := E.env.pts
END RegS;

PROCEDURE RegSr(VAR v: R.Value);
BEGIN v.i := E.env.apts
END RegSr;

PROCEDURE RegPs(VAR v: R.Value);
BEGIN v.i := E.env.pts * 3
END RegPs;

PROCEDURE RegPsr(VAR v: R.Value);
BEGIN v.i := E.env.apts * 3
END RegPsr;

PROCEDURE RegF(VAR v: R.Value);
BEGIN v.i := E.env.font
END RegF;

PROCEDURE RegW(VAR v: R.Value);
BEGIN v.i := FT.widthp
END RegW;

PROCEDURE RegB(VAR v: R.Value);
BEGIN v.i := FT.bd[E.env.font]
END RegB;

PROCEDURE RegZero(VAR v: R.Value);
BEGIN v.i := 0
END RegZero;

PROCEDURE RegSs(VAR v: R.Value);
BEGIN v.i := E.env.spacesz
END RegSs;

PROCEDURE RegSss(VAR v: R.Value);
BEGIN v.i := E.env.sesspsz
END RegSss;

PROCEDURE RegMinss(VAR v: R.Value);
BEGIN
  IF E.env.minspsz # 0 THEN v.i := E.env.minspsz ELSE v.i := E.env.spacesz END
END RegMinss;

PROCEDURE RegLetss(VAR v: R.Value);
BEGIN v.i := E.env.letspsz
END RegLetss;

(* Output (n10.c) *)

(* the C's % on ints, which truncates toward 0, for b > 0 *)
PROCEDURE Rem(a, b: INTEGER): INTEGER;
BEGIN
  IF a >= 0 THEN RETURN a MOD b ELSE RETURN -((-a) MOD b) END
END Rem;

(* a table string, up to its 0X *)
PROCEDURE PutS(s: S.String);
BEGIN
  IF s # NIL THEN O.PutStr(s^) END
END PutS;

PROCEDURE Empty(s: S.String): BOOLEAN;
BEGIN
  RETURN (s = NIL) OR (s[0] = 0X)
END Empty;

(* utf8oc: what .utf8conv (or -Tlocale's start) maps a character
   code to in the output *)
PROCEDURE FindConv(k: INTEGER): Conv;
VAR p: Conv;
BEGIN
  p := convs;
  WHILE (p # NIL) & (p.code # k) DO p := p.next END;
  RETURN p
END FindConv;

PROCEDURE SetConv(k: INTEGER; s: S.String);
VAR p: Conv;
BEGIN
  p := FindConv(k);
  IF p = NIL THEN NEW(p); p.code := k; p.next := convs; convs := p END;
  p.s := s
END SetConv;

PROCEDURE DelConv(k: INTEGER);
VAR p, q: Conv;
BEGIN
  p := convs; q := NIL;
  WHILE (p # NIL) & (p.code # k) DO q := p; p := p.next END;
  IF p # NIL THEN
    IF q = NIL THEN convs := p.next ELSE q.next := p.next END
  END
END DelConv;

PROCEDURE Str(s-: ARRAY OF CHAR): S.String;
VAR r: S.String; i: INTEGER;
BEGIN
  i := 0; WHILE (i < LEN(s)) & (s[i] # 0X) DO INC(i) END;
  NEW(r, i + 1); r[i] := 0X;
  WHILE i > 0 DO DEC(i); r[i] := s[i] END;
  RETURN r
END Str;

(* wctomb in a UTF-8 locale: code u's bytes as a string, empty if it is
   not a character *)
PROCEDURE Mb(u: INTEGER): S.String;
VAR buf: ARRAY 8 OF CHAR; n: INTEGER;
BEGIN
  n := 0;
  IF ~Ma.PutUtf8(u, buf, n) THEN n := 0 END;
  buf[n] := 0X;
  RETURN Str(buf)
END Mb;

(* caseutf8conv: .utf8conv c [o], the output of c made o's: o's byte,
   its UTF-8, or its table string; with no o, c's own again *)
PROCEDURE CaseUtf8conv;
VAR i, o: INTEGER; tc: Tchar; s: S.String; b: ARRAY 2 OF CHAR;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  i := C.Cbits(I.Getch());
  IF I.Skip(FALSE) THEN DelConv(i)
  ELSE
    tc := I.Getch(); o := C.Cbits(tc);
    IF o < 256 THEN b[0] := CHR(o); b[1] := 0X; s := Str(b)
    ELSIF multi & (o >= FT.nchtab + Spec) THEN s := Mb(Tr2un(o))
    ELSIF o - Spec < t.count THEN s := Str(t.codetab[o - Spec]^)
    ELSE
      (* a name .char added: the C copies the string past codetab's
         end; here it is empty (decision 11) *)
      s := Str("")
    END;
    SetConv(i, s)
  END
END CaseUtf8conv;

(* plot: x[i..], a table string's part in plot mode, put out between
   ploton and plotoff: bytes with the top bit move by the table's up,
   down, left or right, as many times as their low five bits say, 0
   ending it; % quotes the next byte. Gives where x goes on. *)
PROCEDURE Plot(x: S.String; i: INTEGER): INTEGER;
VAR j: S.String; b, n: INTEGER;
BEGIN
  PutS(t.ploton);
  IF ORD(x[i]) = 80H THEN INC(i) END;
  LOOP
    IF x[i] = 0X THEN EXIT END;
    b := ORD(x[i]);
    IF x[i] = "%" THEN
      INC(i);
      (* the C puts the 0X out and reads on past it (decision 11) *)
      O.Put(x[i]);
      IF x[i] = 0X THEN EXIT END
    ELSIF b >= 80H THEN
      IF ODD(b DIV 40H) THEN
        IF ODD(b DIV 20H) THEN j := t.up ELSE j := t.down END
      ELSE
        IF ODD(b DIV 20H) THEN j := t.left ELSE j := t.right END
      END;
      n := b MOD 20H;
      IF n = 0 THEN INC(i); EXIT END;
      WHILE n > 0 DO PutS(j); DEC(n) END
    ELSE O.Put(x[i])
    END;
    INC(i)
  END;
  PutS(t.plotoff);
  RETURN i
END Plot;

PROCEDURE PutN(s: S.String; n: INTEGER);
BEGIN
  WHILE n > 0 DO PutS(s); DEC(n) END
END PutN;

PROCEDURE PutC(c: CHAR; n: INTEGER);
BEGIN
  WHILE n > 0 DO O.Put(c); DEC(n) END
END PutC;

(* move: the motion pending, lead down and esc across, put out: by
   newlines (or flr's up), half lines, spaces (and tabs under -h) or
   backspaces, the rest in plot mode if the terminal has it *)
PROCEDURE Move;
VAR k, iesct, dt: INTEGER; i, j, p, q: S.String; atStart: BOOLEAN;
BEGIN
  iesct := esct;
  INC(esct, esc);
  atStart := esct = 0;
  IF atStart THEN i := nl ELSE i := empty END;
  j := t.hlf; p := t.right; q := t.down;
  IF lead # 0 THEN
    IF lead < 0 THEN
      lead := -lead; i := t.flr; j := t.hlr; q := t.up
    END;
    IF ~Empty(i) THEN
      k := lead DIV t.newline; lead := lead MOD t.newline;
      PutN(i, k)
    END;
    IF ~Empty(j) THEN
      k := lead DIV t.halfline; lead := lead MOD t.halfline;
      PutN(j, k)
    ELSE  (* no half line forward, not at the line's start *)
      k := lead DIV t.newline; lead := lead MOD t.newline;
      IF k > 0 THEN esc := esct END;
      PutN(nl, k)
    END
  END;
  IF esc # 0 THEN
    IF esc < 0 THEN
      esc := -esc; j := bs; p := t.left
    ELSE
      j := sp;
      IF hflg THEN
        LOOP
          dt := dtab - Rem(iesct, dtab);
          IF (dt > esc) OR (Rem(dt, t.em) # 0) THEN EXIT END;
          O.Put(09X);
          DEC(esc, dt); INC(iesct, dt)
        END
      END
    END;
    k := esc DIV t.em; esc := esc MOD t.em;
    PutN(j, k)
  END;
  IF ~Empty(t.ploton) & ((esc # 0) OR (lead # 0)) THEN
    PutS(t.ploton);
    PutN(p, esc DIV t.hor);
    PutN(q, lead DIV t.vert);
    PutS(t.plotoff)
  END;
  esc := 0; lead := 0
END Move;

(* -Tansi's underline, which tab.ansi has no strings for: the
   terminal's own (SGR 4 and 24) *)
PROCEDURE PutUl(on: BOOLEAN);
BEGIN
  O.Put(1BX);
  IF on THEN O.PutStr("[4m") ELSE O.PutStr("[24m") END
END PutUl;

PROCEDURE Bold(f: INTEGER): INTEGER;
BEGIN
  IF (f >= 0) & (f < LEN(FT.bd^)) THEN RETURN FT.bd[f] END;
  RETURN 0
END Bold;

(* Colors, under -Tansi (PLAN.md, Phase 17.4, the user's #2b and
   #4a). The value of \X'SetColor:value' (the color macros' .CL), as
   dpost reads it (NewColor, SetColor): in lower case, blanks and
   colons before it skipped, cut at a newline. A value beginning with a
   letter names a color, and a background after it, "on" between them
   or not; color.ps's eight names are SGR's 30 to 37 (40 to 47 for a
   background), but black, which .CL with no arguments sets back to
   and which is the terminal's default (39, 49), since a terminal may
   be light on dark. A name color.ps hasn't is black, and a pair with
   one it hasn't white on black, as color.ps makes them. "r g b rgb",
   "h s b hsb" and "c m y k cmyk" are 24-bit colors (38;2;r;g;b) on
   the default background. Any other value, PostScript for dpost, is
   passed over. Numbers are reckoned in millionths, as integers, so
   every machine gives the same; each is held to 0..1, as PostScript's
   operators hold them. *)

(* d after s, cut at s's end *)
PROCEDURE Append(VAR s: ARRAY OF CHAR; d-: ARRAY OF CHAR);
VAR k, j: INTEGER;
BEGIN
  k := 0; WHILE s[k] # 0X DO INC(k) END;
  j := 0;
  WHILE (d[j] # 0X) & (k < LEN(s) - 1) DO s[k] := d[j]; INC(k); INC(j) END;
  s[k] := 0X
END Append;

(* the color's code in color.ps's eight, 0 to 7 as SGR orders them,
   or -1 *)
PROCEDURE ColorCode(name-: ARRAY OF CHAR): INTEGER;
BEGIN
  IF name = "black" THEN RETURN 0
  ELSIF name = "red" THEN RETURN 1
  ELSIF name = "green" THEN RETURN 2
  ELSIF name = "yellow" THEN RETURN 3
  ELSIF name = "blue" THEN RETURN 4
  ELSIF name = "magenta" THEN RETURN 5
  ELSIF name = "cyan" THEN RETURN 6
  ELSIF name = "white" THEN RETURN 7
  END;
  RETURN -1
END ColorCode;

(* n (0 to 7) as an SGR parameter, base 30 or 40, black the default *)
PROCEDURE AddCode(VAR sgr: ARRAY OF CHAR; n, base: INTEGER);
VAR k: INTEGER; d: ARRAY 3 OF CHAR;
BEGIN
  IF n = 0 THEN n := base + 9 ELSE n := base + n END;
  d[0] := CHR(ORD("0") + n DIV 10); d[1] := CHR(ORD("0") + n MOD 10);
  d[2] := 0X;
  k := 0; WHILE sgr[k] # 0X DO INC(k) END;
  IF k > 0 THEN sgr[k] := ";"; INC(k); sgr[k] := 0X END;
  Append(sgr, d)
END AddCode;

(* x, in millionths held to 0..1, as 0..255, after ";" *)
PROCEDURE AddByte(VAR sgr: ARRAY OF CHAR; x: LONGINT);
VAR n, k: INTEGER; d: ARRAY 5 OF CHAR;
BEGIN
  IF x < 0 THEN x := 0 ELSIF x > Unit THEN x := Unit END;
  n := SHORT((x * 255 + Unit DIV 2) DIV Unit);
  d[0] := ";"; k := 1;
  IF n >= 100 THEN d[k] := CHR(ORD("0") + n DIV 100); INC(k) END;
  IF n >= 10 THEN d[k] := CHR(ORD("0") + n DIV 10 MOD 10); INC(k) END;
  d[k] := CHR(ORD("0") + n MOD 10); d[k + 1] := 0X;
  Append(sgr, d)
END AddByte;

(* a number at v[p], in millionths held to 0..1, p past it; FALSE if
   there is none *)
PROCEDURE Number(v-: ARRAY OF CHAR; VAR p: INTEGER; VAR x: LONGINT): BOOLEAN;
VAR neg, any: BOOLEAN; scale: LONGINT;
BEGIN
  neg := FALSE; any := FALSE; x := 0;
  IF (v[p] = "-") OR (v[p] = "+") THEN neg := v[p] = "-"; INC(p) END;
  WHILE (v[p] >= "0") & (v[p] <= "9") DO
    IF x <= Unit THEN x := x * 10 + Unit * (ORD(v[p]) - ORD("0")) END;
    any := TRUE; INC(p)
  END;
  IF v[p] = "." THEN
    INC(p); scale := Unit DIV 10;
    WHILE (v[p] >= "0") & (v[p] <= "9") DO
      INC(x, scale * (ORD(v[p]) - ORD("0"))); scale := scale DIV 10;
      any := TRUE; INC(p)
    END
  END;
  IF neg OR (x < 0) THEN x := 0 ELSIF x > Unit THEN x := Unit END;
  RETURN any & ((v[p] = " ") OR (v[p] = 09X))
END Number;

(* hue, saturation and brightness as red, green and blue, as
   PostScript's sethsbcolor makes them *)
PROCEDURE HsbToRgb(h, sat, v: LONGINT; VAR r, g, b: LONGINT);
VAR i, f, pp, q, tt: LONGINT;
BEGIN
  h := h * 6; i := h DIV Unit; f := h MOD Unit;
  IF i >= 6 THEN i := 0 END;
  pp := v * (Unit - sat) DIV Unit;
  q := v * (Unit - sat * f DIV Unit) DIV Unit;
  tt := v * (Unit - sat * (Unit - f) DIV Unit) DIV Unit;
  CASE i OF
  | 0: r := v; g := tt; b := pp
  | 1: r := q; g := v; b := pp
  | 2: r := pp; g := v; b := tt
  | 3: r := pp; g := q; b := v
  | 4: r := tt; g := pp; b := v
  | 5: r := v; g := pp; b := q
  END
END HsbToRgb;

(* sgr, the SGR parameters of the color value v gives (NewColor's
   text, lower case); FALSE if v is not one this reads *)
PROCEDURE ParseColor(v-: ARRAY OF CHAR; VAR sgr: ARRAY OF CHAR): BOOLEAN;
VAR p, n, fg, bg: INTEGER; x: ARRAY 4 OF LONGINT; r, g, b: LONGINT;
  w1, w2: ARRAY 64 OF CHAR;

  PROCEDURE Word(VAR w: ARRAY OF CHAR);
  VAR k: INTEGER;
  BEGIN
    WHILE v[p] = " " DO INC(p) END;
    k := 0;
    WHILE (v[p] # 0X) & (v[p] # " ") DO
      IF k < LEN(w) - 1 THEN w[k] := v[p]; INC(k) END;
      INC(p)
    END;
    w[k] := 0X
  END Word;

BEGIN
  sgr[0] := 0X; p := 0;
  IF v[0] = 0X THEN
    AddCode(sgr, 0, 30); AddCode(sgr, 0, 40); RETURN TRUE
  ELSIF (v[0] >= "a") & (v[0] <= "z") THEN
    Word(w1); Word(w2);
    IF w2 = "on" THEN Word(w2) END;
    fg := ColorCode(w1);
    IF w2[0] = 0X THEN
      IF fg < 0 THEN fg := 0 END; bg := 0
    ELSE
      bg := ColorCode(w2);
      IF (fg < 0) OR (bg < 0) THEN fg := 7; bg := 0 END
    END;
    AddCode(sgr, fg, 30); AddCode(sgr, bg, 40);
    RETURN TRUE
  END;
  n := 0;
  LOOP
    WHILE v[p] = " " DO INC(p) END;
    IF (n = LEN(x)) OR ~((v[p] >= "0") & (v[p] <= "9") OR (v[p] = ".")
        OR (v[p] = "-") OR (v[p] = "+")) THEN EXIT
    END;
    IF ~Number(v, p, x[n]) THEN RETURN FALSE END;
    INC(n)
  END;
  Word(w1); Word(w2);
  IF w2[0] # 0X THEN RETURN FALSE
  ELSIF (w1 = "rgb") & (n = 3) THEN r := x[0]; g := x[1]; b := x[2]
  ELSIF (w1 = "hsb") & (n = 3) THEN HsbToRgb(x[0], x[1], x[2], r, g, b)
  ELSIF (w1 = "cmyk") & (n = 4) THEN
    r := Unit - x[0] - x[3]; g := Unit - x[1] - x[3];
    b := Unit - x[2] - x[3]
  ELSE RETURN FALSE
  END;
  COPY("38;2", sgr); AddByte(sgr, r); AddByte(sgr, g); AddByte(sgr, b);
  AddCode(sgr, 0, 40);
  RETURN TRUE
END ParseColor;

(* xcopy: a \X's text, SetColor's value a Color tchar, anything else
   0, passed over *)
PROCEDURE XCopy(text-: ARRAY OF CHAR): C.Tchar;
VAR i, j: INTEGER; v: ARRAY 500 OF CHAR; sgr: ARRAY 64 OF CHAR;
  n: ColorTable; head: ARRAY 9 OF CHAR;
BEGIN
  i := 0;
  WHILE (i < 8) & (text[i] # 0X) DO head[i] := text[i]; INC(i) END;
  head[i] := 0X;
  IF (head # "SetColor") OR (text[i] # ":") & (text[i] # " ") THEN
    RETURN 0
  END;
  WHILE (text[i] = " ") OR (text[i] = ":") DO INC(i) END;
  j := 0;
  WHILE (text[i] # 0X) & (text[i] # 0AX) DO
    IF (text[i] >= "A") & (text[i] <= "Z") THEN
      v[j] := CHR(ORD(text[i]) - ORD("A") + ORD("a"))
    ELSIF text[i] = 09X THEN v[j] := " "
    ELSE v[j] := text[i]
    END;
    INC(i); INC(j)
  END;
  WHILE (j > 0) & (v[j - 1] = " ") DO DEC(j) END;
  v[j] := 0X;
  IF ~ParseColor(v, sgr) THEN RETURN 0 END;
  i := 0;
  WHILE (i < ncolors) & ~S.Equal(colors[i]^, sgr) DO INC(i) END;
  IF i = ncolors THEN
    IF ncolors = LEN(colors^) THEN
      NEW(n, 2 * ncolors);
      FOR j := 0 TO ncolors - 1 DO n[j] := colors[j] END;
      colors := n
    END;
    colors[i] := S.New(sgr); INC(ncolors)
  END;
  RETURN Es.MkXFunc(C.Color, i)
END XCopy;

(* the color the text is in, told the terminal if it isn't the one
   it was last told *)
PROCEDURE AnsiColor;
BEGIN
  IF color # ocolor THEN
    O.Put(1BX); O.Put("["); PutS(colors[color]); O.Put("m");
    ocolor := color
  END
END AnsiColor;

(* Under -Tansi, the terminal told what changes of italic, bold and
   underline the next character needs. The underline font (.ul's, and
   I) is italic but in .cu's text, which is underlined instead (the
   user's #1b, PLAN.md, Phase 17.4); BI is italic and bold always. *)
PROCEDURE AnsiFont(xfont: INTEGER);
VAR it, bd: BOOLEAN;
BEGIN
  it := (xfont = Fi.ulfont) & ~cuMode OR (xfont = BiFont);
  bd := Bold(xfont) # 0;
  IF oul & ~cuMode THEN PutUl(FALSE) END;
  IF oit & ~it THEN PutS(t.itoff) END;
  IF obd & ~bd THEN PutS(t.bdoff) END;
  IF it & ~oit THEN PutS(t.iton) END;
  IF bd & ~obd THEN PutS(t.bdon) END;
  IF cuMode & ~oul THEN PutUl(TRUE) END;
  oit := it; obd := bd; oul := cuMode;
  oxfont := xfont
END AnsiFont;

(* ptout1: the line in oline put out, its motions gathered into esc
   and lead and put out before each character *)
PROCEDURE Ptout1;
VAR q, k, w, j, jj, phyw, xfont, oj, c: INTEGER; i: Tchar;
  isesc, allesc: BOOLEAN; s, mb: S.String; cv: Conv;
BEGIN
  FOR q := 0 TO olinep - 1 DO
    i := oline[q];
    IF C.IsMot(i) THEN
      j := C.AbsMot(i);
      IF C.IsNMot(i) THEN j := -j END;
      IF C.IsVMot(i) THEN INC(lead, j) ELSE INC(esc, j) END
    ELSE
      k := C.Cbits(i);
      IF k <= Space THEN
        IF k = Space THEN INC(esc, t.char)
        ELSIF C.IsXFunc(i, C.Color) THEN color := C.Sbits(i)
        ELSIF C.IsXFunc(i, C.CuOn) THEN cuMode := TRUE
        ELSIF C.IsXFunc(i, C.CuOff) THEN
          (* off at once, before the motions after it, so the space
             after a .cu line's last word is not underlined *)
          cuMode := FALSE;
          IF oul THEN PutUl(FALSE); oul := FALSE END
        ELSIF (k = 1BH) OR (k = 7) OR (k = 0EH) OR (k = 0FH) THEN
          O.Put(CHR(k))
        END
      ELSE
        IF multi & (k >= FT.nchtab + Spec) THEN
          jj := RoffCtype.Width(Tr2un(k));
          IF (jj < 0) OR (jj >= LEN(csiWidth)) THEN jj := 0 END;
          phyw := t.char * csiWidth[jj]
        ELSIF k < LEN(t.width^) THEN phyw := t.char * t.width[k]
        ELSE phyw := 0  (* past the table: the C reads past it *)
        END;
        w := phyw;
        IF C.IsZbit(i) THEN w := 0 END;
        IF (esc # 0) OR (lead # 0) THEN Move END;
        INC(esct, w);
        xfont := C.Fbits(i);
        IF t.ansi THEN
          AnsiColor; AnsiFont(xfont);
          (* .cu's spaces, made "_" in font 1 by GetText, are spaces
             the terminal underlines *)
          IF cuMode & (k = ORD("_")) & (xfont = 1) THEN k := Space END
        ELSIF xfont # oxfont THEN
          IF (oxfont = Fi.ulfont) OR (oxfont = BiFont) THEN
            PutS(t.itoff)
          END;
          IF Bold(oxfont) # 0 THEN PutS(t.bdoff) END;
          IF (xfont = Fi.ulfont) OR (xfont = BiFont) THEN PutS(t.iton) END;
          IF Bold(xfont) # 0 THEN PutS(t.bdon) END;
          oxfont := xfont
        END;
        IF ((xfont = Fi.ulfont) OR (xfont = BiFont)) & Empty(t.iton) THEN
          PutC("_", w DIV t.char); PutC(08X, w DIV t.char)
        END;
        j := Bold(xfont);
        IF (j # 0) & Empty(t.bdon) THEN INC(j) ELSE j := 1 END;
        cv := NIL;
        IF t.utf8 THEN cv := FindConv(k) END;
        IF cv # NIL THEN PutS(cv.s)
        ELSIF k < 128 THEN
          O.Put(CHR(k));
          WHILE j > 1 DO O.Put(08X); O.Put(CHR(k)); DEC(j) END
        ELSIF multi & (k >= FT.nchtab + Spec) THEN
          mb := Mb(Tr2un(k));
          (* a code of 0 (a .char name .rchar removed): nothing, as
             troff and groff write; the C's wctomb writes a NUL byte
             (PLAN.md, Phase 9.1, chunk 5, #1b) *)
          IF mb[0] # 0X THEN
            PutS(mb);
            WHILE j > 1 DO
              PutC(08X, w DIV t.char); PutS(mb); DEC(j)
            END
          END
        ELSIF k < 256 THEN
          O.Put(CHR(k));
          WHILE j > 1 DO O.Put(08X); O.Put(CHR(k)); DEC(j) END
        ELSIF k >= FT.nchtab + Spec THEN
          O.Put(CHR((k - FT.nchtab - Spec) MOD 256))
        ELSE
          s := t.codetab[k - Spec];
          LOOP
            c := 0; allesc := TRUE; oj := j;
            WHILE s[c] # 0X DO
              IF ORD(s[c]) >= 80H THEN
                c := Plot(s, c);
                O.Put(" ");
                allesc := FALSE
              ELSE
                isesc := s[c] = "%";
                IF isesc THEN INC(c) ELSE allesc := FALSE END;
                O.Put(s[c]);
                IF s[c] = 0X THEN
                  (* a % at the end: the C reads on past the 0X
                     (decision 11) *)
                ELSIF s[c] = 1BX THEN
                  INC(c); O.Put(s[c])
                ELSIF (s[c] # 08X) & ~isesc THEN
                  FOR jj := 2 TO oj DO O.Put(08X); O.Put(s[c]) END
                END;
                (* an ESC or % at the end stops there, where the C
                   reads on past the 0X (decision 11) *)
                IF s[c] # 0X THEN INC(c) END
              END
            END;
            DEC(j);
            IF ~allesc OR (j <= 0) THEN EXIT END;
            O.Put(08X)
          END
        END;
        IF w = 0 THEN PutC(08X, phyw DIV t.char) END
      END
    END
  END
END Ptout1;

(* Under -Tansi (PLAN.md, Phase 17.4), each line's bold and italic
   turned off at its end, and the font taken as R, so the next line
   turns back on what is still in force: every line stands alone, for
   a pager started on a later line, grep or head. Upstream's tables,
   whose bold and italic strings are empty or not ANSI's, keep the C's
   way, the font carried from line to line. *)
PROCEDURE EndLine;
BEGIN
  IF oul THEN PutUl(FALSE) END;
  IF oit THEN PutS(t.itoff) END;
  IF obd THEN PutS(t.bdoff) END;
  IF ocolor # 0 THEN
    O.Put(1BX); O.Put("["); PutS(colors[0]); O.Put("m"); ocolor := 0
  END;
  oit := FALSE; obd := FALSE; oul := FALSE;
  oxfont := 1
END EndLine;

(* ptout: i into the line, which a newline puts out: its leading, the
   line, the table's newline, the leading after *)
PROCEDURE Ptout(i: Tchar);
VAR o: Tchars; k: INTEGER;
BEGIN
  IF (C.Cbits(i) = C.Filler) OR C.IsAdjSpc(i) THEN RETURN END;
  IF C.Cbits(i) # 0AH THEN
    IF olinep = LEN(oline^) THEN
      NEW(o, LEN(oline^) + 100);
      FOR k := 0 TO olinep - 1 DO o[k] := oline[k] END;
      oline := o
    END;
    oline[olinep] := i; INC(olinep);
    RETURN
  END;
  INC(lead, O.dip.blss + E.env.lss - t.newline);
  O.dip.blss := 0;
  esct := 0; esc := 0;
  IF olinep > 0 THEN
    Move; Ptout1;
    IF t.ansi THEN EndLine END;
    PutS(t.twnl)
  ELSE
    INC(lead, t.newline); Move
  END;
  INC(lead, O.dip.alss);
  O.dip.alss := 0;
  olinep := 0
END Ptout;

(* dostop: -s's stop: the output written, and a byte read from the
   standard error, the terminal *)
(* n7.c's gettch, TroffLine's getText: in the underline font (.ul,
   .cu, and italic, which nroff underlines), .cu underlines a space as
   "_" in font 1, and the rest underline only letters and digits,
   setting the others in font 1 (the C's "for now, just do letters,
   digits and certain special chars"). The C's test past ASCII is a
   code below c_isalnum, the table's "__" or, as no table has one,
   NROFFCHARS, which cuts the characters outside the table (UTF-8 text,
   \[uXXXX], \[charNNN]) at a point the table's size sets; the C never
   shows it, since it drops their font. Here every one of them is
   underlined, as groff does, but for ASCII's codes, which keep ASCII's
   rule (an ' may come as code 39 outside the table, as in the man
   pages' "User's"): the user's choice #1c (PLAN.md, Phase 9.2).
   Under -Tansi, whose italic is the terminal's own, the rule is not
   applied, so punctuation is italic too (PLAN.md, Phase 17.4); .cu's
   spaces are still underscores in font 1, which Ptout1 writes as
   underlined spaces, and its text is put between a CuOn and a CuOff. *)
(* i, read, pushed back to be read next; a newline is not yet read
   (nlflg), so the CuOff given in its place is a character of the
   line. TroffLine keeps getch's own lookahead, ch, for itself *)
PROCEDURE Hold(i: C.Tchar);
BEGIN
  IF C.Cbits(i) = 0AH THEN I.nlflg := FALSE END;
  I.Unget(i)
END Hold;

PROCEDURE GetText(): C.Tchar;
VAR i: C.Tchar; j: INTEGER; cu: BOOLEAN;
BEGIN
  i := I.Getch();
  j := C.Cbits(i);
  IF t.ansi & ~I.abandoned & ~C.IsMot(i) THEN
    (* .cu's text, a run of characters in the underline font while .cu
       is in force (which, as in the C, .cu 0 and the end of its lines
       leave in force, setting back only the font), between a CuOn and
       a CuOff; the CuOff comes before the newline, so that the space
       the newline becomes is not underlined *)
    cu := (E.env.cu # 0) & (C.Fbits(i) = Fi.ulfont) & (j # 0AH);
    IF inCu & ~cu THEN
      inCu := FALSE; Hold(i); RETURN Es.MkXFunc(C.CuOff, 0)
    ELSIF ~inCu & cu THEN
      inCu := TRUE; Hold(i); RETURN Es.MkXFunc(C.CuOn, 0)
    END
  END;
  IF C.IsMot(i) OR (C.Fbits(i) # Fi.ulfont) THEN RETURN i END;
  IF t.ansi & (E.env.cu = 0) THEN RETURN i END;
  IF E.env.cu # 0 THEN
    IF (j < LEN(FT.trtab^)) & (FT.trtab[j] = ORD(" ")) THEN
      i := C.SetFbits(C.SetCbits(i, ORD("_")), 1)
    END
  ELSIF j <= 127 THEN
    IF ~RoffCtype.IsAlnum(j) THEN i := C.SetFbits(i, 1) END
  ELSIF j >= FT.nchtab + Spec THEN
    j := j - FT.nchtab - Spec;
    IF (j <= 127) & ~RoffCtype.IsAlnum(j) THEN i := C.SetFbits(i, 1) END
  ELSIF j < FT.cIsalnum THEN i := C.SetFbits(i, 1)
  END;
  RETURN i
END GetText;

PROCEDURE Dostop;
VAR buf: ARRAY 1 OF CHAR; n: LONGINT; err: UnixErrors.Error;
BEGIN
  O.Flusho;
  IF UnixFiles.Read(2, buf, 0, 1, n, err) THEN END
END Dostop;

(* flusho's first write: twinit *)
PROCEDURE FirstWrite;
VAR n: INTEGER;
BEGIN
  n := 0;
  WHILE t.twinit[n] # 0X DO INC(n) END;
  IF n > 0 THEN RoffOut.Bytes(t.twinit^, n) END
END FirstWrite;

(* done2's: the motion pending put out *)
PROCEDURE Stop;
BEGIN
  Move; O.Flusho
END Stop;

(* twdone: at the end, what is not written dropped, twrest written,
   and .pi's program waited for *)
(* n5.c's save_tty, for -q: whether standard input is a terminal that
   echoes, kept to give back at the end (restore_tty) *)
PROCEDURE SaveTty*;
VAR err: UnixErrors.Error;
BEGIN
  ttySaved := UnixTerminals.Echo(0, ttyEcho, err)
END SaveTty;

(* echo_off and echo_on: .rd's input not echoed under -q, and echoed
   again at its end, if save_tty found a terminal *)
PROCEDURE Echo(on: BOOLEAN);
VAR err: UnixErrors.Error;
BEGIN
  IF ttySaved & UnixTerminals.SetEcho(0, on, err) THEN END
END Echo;

PROCEDURE TwDone;
BEGIN
  O.DropOutput;
  PutS(t.twrest);
  O.Flusho;
  O.ClosePipe;
  Echo(ttyEcho)  (* restore_tty *)
END TwDone;

(* The device's methods *)

PROCEDURE (d: Terminal) Width*(c: Tchar): INTEGER;
BEGIN RETURN Width(c)
END Width;

PROCEDURE (d: Terminal) KernAdjust*(c, e: Tchar): INTEGER;
BEGIN RETURN 0
END KernAdjust;

PROCEDURE (d: Terminal) Mchbits*;
BEGIN Mchbits
END Mchbits;

PROCEDURE (d: Terminal) FindFt*(i: INTEGER; required: BOOLEAN): INTEGER;
BEGIN RETURN FindFt(i, required)
END FindFt;

PROCEDURE (d: Terminal) Tr2un*(i, f: INTEGER): INTEGER;
BEGIN RETURN Tr2un(i)
END Tr2un;

PROCEDURE (d: Terminal) Ptout*(c: Tchar);
BEGIN Ptout(c)
END Ptout;

PROCEDURE (d: Terminal) Ptlead*;
BEGIN Move
END Ptlead;

(* newpage: only counted *)
PROCEDURE (d: Terminal) NewPage*(n: INTEGER);
BEGIN INC(O.realpage)
END NewPage;

PROCEDURE (d: Terminal) Pttrailer*;
END Pttrailer;

(* dostop: no form feed is put either way *)
PROCEDURE (d: Terminal) Dostop*(nofeed: BOOLEAN);
BEGIN Dostop
END Dostop;

PROCEDURE (d: Terminal) CharCode*(name-: ARRAY OF CHAR): INTEGER;
  VAR k: INTEGER;
BEGIN
  k := Term.Find(t, name);
  IF k = 0 THEN k := Term.Add(t, name) END;
  RETURN k
END CharCode;

(* Starting *)

(* nroff.d/pt.h's casedummy requests; set once every module has
   registered its requests, since some (.elpchar, .fchar) are set by
   modules started after the terminal *)
PROCEDURE SetDummies*;
CONST
  List = "track fallback hidechar fzoom kern papersize mediasize lhang rhang kernpair kernbefore kernafter ftr feature trimat bleedat cropat fspacewidth spacewidth fdeferlig fkern minss letadj adjletpen adjpenalty elpchar elppen exhyp lastlinestretch letcalc letpen letshp letspc letstren letthresh linepenalty looseness overrunpenalty rhanglevel wrdspc wscalc wsmark wsmin wswarn ps lg flig cs ss cf psbb fchar ";
VAR name: ARRAY 24 OF CHAR; s: ARRAY LEN(List) + 1 OF CHAR; i, j: INTEGER;
BEGIN
  s := List; i := 0; j := 0;
  WHILE s[i] # 0X DO
    IF s[i] = " " THEN name[j] := 0X; T.Set(name, Dummy); j := 0
    ELSE name[j] := s[i]; INC(j)
    END;
    INC(i)
  END
END SetDummies;

(* ptinit: the table for -T name read from prefix + name (prefix the
   C's termtab), and the formatter set up for it: its units, fonts R,
   I, B, BI and S at 1 to 5, its characters, the environment's spaces,
   tabs and lengths, and this module's requests, escapes and registers
   hooked in. utf8Locale is the C's test that the locale is UTF-8,
   which -Tlocale reads tab.utf8 for; multi its multi_locale; eqflg
   -e's, which moves by the terminal's finest steps. Gives 0, or the
   status Term.Read gives, its message written. *)
PROCEDURE Init*(prefix-, name-: ARRAY OF CHAR;
    utf8Locale, multiLocale, eqflg: BOOLEAN): INTEGER;
VAR d: Terminal; status, i: INTEGER;
BEGIN
  status := Term.Read(prefix, name, utf8Locale, t);
  IF status # 0 THEN RETURN status END;
  multi := multiLocale; E.NoLetters;
  csiWidth[0] := 1; csiWidth[1] := 1; csiWidth[2] := 2; csiWidth[3] := 3;
  IF t.utf8 THEN csiWidth[0] := 0 END;
  IF t.ansi THEN
    NEW(colors, 8); colors[0] := S.New("39;49"); ncolors := 1;
    O.xcopy := XCopy
  END;
  NEW(d); d.terminal := TRUE; d.hor := t.hor; d.adj := t.adj;
  d.lp := t.lp; d.utf8 := t.utf8; Dev.dev := d;
  N.nroff := TRUE; N.inch := Inch;
  IF eqflg THEN N.hor := t.hor ELSE N.hor := t.adj END;
  N.vert := t.vert; N.em := Em;
  Es.halfline := t.halfline;
  FT.Init(NFont);
  FT.label[1] := ORD("R"); FT.label[2] := ORD("I"); FT.label[3] := ORD("B");
  FT.label[4] := C.Pair(ORD("B"), ORD("I")); FT.label[5] := ORD("S");
  FT.bd[3] := initbd; FT.bd[4] := 3;
  FT.nfonts := 5; FT.smnt := 5;
  FT.nchtab := t.count;
  SpecNames;
  E.env.sps := t.em; E.env.ses := t.em; E.env.ics := 2 * t.em;
  dtab := 8 * t.em;  (* -h's too *)
  FOR i := 0 TO 15 DO E.env.tabtab[i] := dtab * (i + 1) END;
  E.env.spacesz := Inch DIV 10; E.env.sesspsz := E.env.spacesz;
  E.env.lss := 12 * Inch DIV 72; E.env.lss1 := E.env.lss;
  E.env.ll := 65 * Inch DIV 10; E.env.ll1 := E.env.ll;
  E.env.lt := E.env.ll; E.env.lt1 := E.env.ll;
  Es.setps := SetPs; Es.setfont := SetFont0; Es.setwd := SetWd;
  Es.setht := SetHt; Es.setslant := SetSlant; Es.width := Width;
  Es.mchbits := Mchbits; Es.setch := SetCh; Es.setabs := SetAbs;
  Es.setanchor := SetAnchor; Es.setlink := SetLink;
  Es.setulink := SetLink;
  I.backspace := Backspace; I.setuc0 := SetUc0;
  Cond.fontExists := FontExists;
  T.Set("ft", CaseFt); T.Set("fp", CaseFp); T.Set("fps", CaseFps);
  T.Set("bd", CaseBd); T.Set("vs", CaseVs);
  R.Enter(".s", RegS); R.Enter(".sr", RegSr); R.Enter(".ps", RegPs);
  R.Enter(".psr", RegPsr); R.Enter(".f", RegF); R.Enter(".w", RegW);
  R.Enter(".b", RegB); R.Enter(".ascender", RegZero);
  R.Enter(".descender", RegZero); R.Enter(".fp", RegZero);
  R.Enter(".fzoom", RegZero); R.Enter(".ss", RegSs);
  R.Enter(".sss", RegSss); R.Enter(".minss", RegMinss);
  R.Enter(".letss", RegLetss);
  T.Add("utf8conv", CaseUtf8conv);
  IF t.utf8 THEN
    SetConv(ORD("-"), Mb(2010H));
    SetConv(ORD("`"), Mb(2018H));
    SetConv(ORD("'"), Mb(2019H))
  END;
  Mchbits;
  RETURN 0
END Init;

(* After TroffOut's Init: the output's hooks made the terminal's *)
PROCEDURE InitOutput*;
BEGIN
  O.firstWrite := FirstWrite;
  L.getText := GetText;
  I.stop := Stop; I.echo := Echo;
  RoffDiag.closeOutput := TwDone;
  O.po := 0  (* n10.c's ptinit's po = PO, nroff's 0 *)
END InitOutput;

BEGIN
  t := NIL; multi := FALSE; hflg := FALSE; initbd := 3; dtab := 0;
  ttySaved := FALSE; ttyEcho := TRUE;
  esc := 0; lead := 0; esct := 0; oxfont := 1;
  oit := FALSE; obd := FALSE; oul := FALSE; cuMode := FALSE; inCu := FALSE;
  colors := NIL; ncolors := 0; ocolor := 0; color := 0;
  NEW(oline, 100); olinep := 0; convs := NIL;
  nl := Str(0AX); empty := Str(""); bs := Str(08X); sp := Str(" ");
  csiWidth[0] := 1; csiWidth[1] := 1; csiWidth[2] := 2; csiWidth[3] := 3
END TroffTerminal.
