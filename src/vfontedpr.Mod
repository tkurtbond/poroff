MODULE vfontedpr;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* vfontedpr: vgrind's filter, which turns a program into troff input
   for tmac's vgrind macros: keywords in bold ("\*(+K ... \*(-K"),
   comments in italic ('+C, '-C), procedures' names in the margin and
   in the index ('FN, '-F), tabs as motions, and troff's special
   bytes escaped. The language's comments, strings, blocks, keywords
   and procedures come from its entry in vgrindefs (VgrindDefs), as
   expressions (VgrindRegexp). vgrind runs it, from the directory of
   programs poroff's commands run (RoffData.libexecDir, PLAN.md, Phase
   17.7), as upstream installs it in its LIBDIR.

   Ported from heirloom-doctools' vgrind/vfontedpr.c (main, putScp,
   putKcp, tabs, width, putcp, isproc, iskw, fgetline), at 2e9b0c6,
   under its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved.  The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	from OpenSolaris "vfontedpr.c	1.17	93/06/03 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)vfontedpr.c	1.4 (gritter) 10/22/05

   What the C does, which this keeps: its options' odd syntax (-d and
   -h take the next argument, -l and -s their own rest, only an
   option's second byte looked at, -f moving a "-" to the end of the
   files, -x giving -n too, a -h with nothing after it an empty
   title); -s's number read digit by digit whatever the bytes, in 32
   bits; a line beginning with "." passed through, ".vS" and ".vE"
   turning -f's formatting on and off; procedures' names kept on a
   stack of 20, each cut to 40 bytes for 'FC; tab stops reckoned as
   the C's width reckons them (a control byte two columns, a wide
   character its width, a byte that begins no character none); a 0X
   byte ending its line (the C's strlen), the newline after it lost.

   What poroff does differently (PLAN.md, Phase 16.1, chunk 2):
   - A byte above 127 is written as it is (#1b); the C's putcp took it
     for a control byte, writing "^" and the byte with 40H set.
   - A last line with no newline is given one (#2b); the C wrote the
     next request ('vE) on the end of it.
   - =M, the date the file was last modified, is standard input's too,
     from fstat (#5a), as the C has it.
   - -d with no file is an error, "missing argument to option -d",
     status 1 (#6b); the C used a null pointer's "(null)". An option
     it doesn't know is an error, "bad option -z", status 1, and so
     is "--", which vgrind never passes; the C skipped them. "no entry for language" and "cannot find vgrindefs
     file" exit 1 (Phase 16.1's #9b); the C exited 0.
   - No limits on a line, a name or an entry (#3b).
   - A second "-" reads what is left of standard input, nothing; the
     C's fclose closed it, and the second fdopen's null pointer
     crashed (decision 11). *)

IMPORT S := RoffStrings, RoffInput, RoffOut, RoffDiag, RoffArgs, RoffData,
  RoffCtype, DpostDate, UnixFiles, UnixErrors, VgrindDefs, R := VgrindRegexp;

CONST
  Standard = 0; Alternate = 1;  (* comtype: cb/ce or ab/ae *)
  PNameLen = 40;  (* a name on the stack, for 'FC *)
  PSMax = 20;  (* the stack's size *)
  Nil = R.Nil;

TYPE
  Strings = POINTER TO ARRAY OF S.String;

VAR
  incomm, instr, inchr: BOOLEAN;  (* in a comment, string, character *)
  nokeyw, doindex, twocol, filter, pass, prccont: BOOLEAN;
  comtype: INTEGER;
  psptr: INTEGER;  (* the current procedure on pstack, or -1 *)
  pstack: ARRAY PSMax OF ARRAY PNameLen + 1 OF CHAR;
  plstack: ARRAY PSMax OF INTEGER;  (* each one's block level *)
  blklevel: INTEGER;
  prclevel: INTEGER;  (* where px allows procedures, or -1 *)
  pname: S.String;  (* the procedure isproc found *)
  tabsize: INTEGER;

  (* the language's *)
  keywds: Strings; nkeywds: LONGINT;
  prcbeg, combeg, comend, acmbeg, acmend, blkbeg, blkend, strbeg,
    strend, chrbeg, chrend, prcenable: R.Expr;
  toplex, prclevelFlag: BOOLEAN;

  line: S.String;  (* the line, the C's Start at 0 *)

PROCEDURE Fatal(s1-, s2-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String(s1); RoffDiag.String(s2); RoffDiag.Ln;
  RoffDiag.End; RoffDiag.Exit(1)
END Fatal;

(* The character beginning at line[i], decoded as glibc's mbtowc
   decodes UTF-8, with its length in n; -1 if none begins there *)
PROCEDURE Decode(i: LONGINT; VAR n: LONGINT): INTEGER;
  VAR c, need, min, b: INTEGER; k: LONGINT;
BEGIN
  c := ORD(line[i]); n := 1;
  IF c < 80H THEN RETURN c END;
  IF (c >= 0C2H) & (c <= 0DFH) THEN need := 1; min := 80H; c := c - 0C0H
  ELSIF (c >= 0E0H) & (c <= 0EFH) THEN need := 2; min := 800H; c := c - 0E0H
  ELSIF (c >= 0F0H) & (c <= 0F7H) THEN need := 3; min := 10000H; c := c - 0F0H
  ELSIF (c >= 0F8H) & (c <= 0FBH) THEN need := 4; min := 200000H; c := c - 0F8H
  ELSIF (c >= 0FCH) & (c <= 0FDH) THEN need := 5; min := 4000000H; c := c - 0FCH
  ELSE RETURN -1
  END;
  k := i + 1;
  WHILE need > 0 DO
    b := ORD(line[k]);
    IF (b < 80H) OR (b > 0BFH) THEN RETURN -1 END;
    c := c * 40H + b - 80H; INC(k); DEC(need)
  END;
  IF (c < min) OR (c >= 0D800H) & (c <= 0DFFFH) OR (c > 10FFFFH) THEN
    RETURN -1
  END;
  n := k - i;
  RETURN c
END Decode;

(* The columns line[s .. os-1] takes (width) *)
PROCEDURE Width(s, os: LONGINT): INTEGER;
  VAR i, w: INTEGER; c: CHAR; r: INTEGER; n: LONGINT;
BEGIN
  i := 0;
  WHILE s < os DO
    c := line[s];
    IF c = 9X THEN
      i := (i + tabsize) - (i + tabsize) MOD tabsize; INC(s)
    ELSIF c < " " THEN INC(i, 2); INC(s)
    ELSIF c >= 80X THEN
      r := Decode(s, n);
      IF r >= 0 THEN
        INC(s, n); w := RoffCtype.Width(r);
        IF w > 0 THEN INC(i, w) END
      ELSE INC(s)
      END
    ELSE INC(i); INC(s)
    END
  END;
  RETURN i
END Width;

(* c as troff input (putcp) *)
PROCEDURE PutC(c: CHAR);
BEGIN
  CASE c OF
  | 0X, 0CX:
  | "{": RoffOut.String("\*(+K{\*(-K")
  | "}": RoffOut.String("\*(+K}\*(-K")
  | "\": RoffOut.String("\e")
  | "_": RoffOut.String("\*_")
  | "-": RoffOut.String("\*-")
  | "`": IF incomm THEN RoffOut.Char("`") ELSE RoffOut.String("\`") END
  | "'": IF incomm THEN RoffOut.Char("'") ELSE RoffOut.String("\'") END
  | ".": RoffOut.String("\&.")
  | "*":
    IF instr OR inchr THEN RoffOut.Char("*")
    ELSE RoffOut.String("\f2*\fP")
    END
  | "/":
    IF instr OR inchr THEN RoffOut.Char("/")
    ELSE RoffOut.String("\f2\h'\w' 'u-\w'/'u'/\fP")
    END
  | 9X, 0AX: RoffOut.Char(c)
  ELSE
    IF c < " " THEN
      RoffOut.Char("^"); RoffOut.Char(CHR(ORD(c) + 40H))
    ELSE
      RoffOut.Char(c)  (* above 127 too: #1b *)
    END
  END
END PutC;

(* Whether the first i bytes of line[s ..], in lower case if oc, are
   kw's (STRNCMP) *)
PROCEDURE SameKw(s: LONGINT; kw: S.String; i: LONGINT): BOOLEAN;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE (k < i) & (R.Lower(line[s + k]) = kw[k]) DO INC(k) END;
  RETURN k = i
END SameKw;

(* The length of the keyword at line[s], or 0 (iskw) *)
PROCEDURE IsKw(s: LONGINT): LONGINT;
  VAR i, k: LONGINT; kw: S.String;
BEGIN
  i := 1;
  WHILE R.IsIdChar(line[s + i]) DO INC(i) END;
  FOR k := 0 TO nkeywds - 1 DO
    kw := keywds[k];
    (* a keyword shorter than i differs at its 0X *)
    IF SameKw(s, kw, i) & ~R.IsIdChar(kw[i]) THEN RETURN i END
  END;
  RETURN 0
END IsKw;

(* line[start .. end] as troff input, keywords in bold unless force
   (putKcp) *)
PROCEDURE PutK(start, end: LONGINT; force: BOOLEAN);
  VAR i: LONGINT; xfld: BOOLEAN;
BEGIN
  xfld := FALSE;
  WHILE start <= end DO
    IF doindex & ((line[start] = " ") OR (line[start] = 9X)) THEN
      (* the index's fields: the first a leader, filling with dots *)
      IF ~xfld THEN RoffOut.Char(1X) END;
      RoffOut.Char(9X); xfld := TRUE;
      WHILE (line[start] = " ") OR (line[start] = 9X) DO INC(start) END
    ELSIF line[start] = 9X THEN
      WHILE line[start] = 9X DO INC(start) END;
      i := Width(0, start) DIV tabsize;
      RoffOut.String("\h'|");
      IF tabsize = 4 THEN RoffOut.Int(i * 5 + 1) ELSE RoffOut.Int(i * 10 + 1) END;
      RoffOut.String("n'")
    ELSE
      i := 0;
      IF ~nokeyw & ~force
          & ((line[start] = "#") OR R.IsIdChar(line[start]))
          & ((start = 0) OR ~R.IsIdChar(line[start - 1])) THEN
        i := IsKw(start)
      END;
      IF i > 0 THEN
        RoffOut.String("\*(+K");
        REPEAT PutC(line[start]); INC(start); DEC(i) UNTIL i = 0;
        RoffOut.String("\*(-K")
      ELSE
        PutC(line[start]); INC(start)
      END
    END
  END
END PutK;

(* Whether a procedure begins on the line, its name in pname (isproc) *)
PROCEDURE IsProc(s: LONGINT): BOOLEAN;
  VAR ok: BOOLEAN;
BEGIN
  pname := S.New("");
  IF prclevelFlag THEN ok := prclevel = blklevel
  ELSE ok := ~toplex OR (blklevel = 0)
  END;
  RETURN ok & (R.Match(line, s, prcbeg, pname) # Nil)
END IsProc;

(* Whether a is before b, b Nil being after everything *)
PROCEDURE Before(a, b: LONGINT): BOOLEAN;
BEGIN
  RETURN (a < b) OR (b = Nil)
END Before;

(* The line as troff input (putScp) *)
PROCEDURE PutScp;
  VAR s, comptr, acmptr, strptr, chrptr, blksptr, blkeptr, k: LONGINT;
    dummy: S.String;
BEGIN
  s := 0; R.escaped := FALSE;
  IF ~(nokeyw OR incomm OR instr) THEN
    IF IsProc(s) THEN
      RoffOut.String("'FN "); RoffOut.String(pname^); RoffOut.Ln;
      IF psptr < PSMax - 1 THEN
        INC(psptr);
        k := 0;
        WHILE (k < PNameLen) & (pname[k] # 0X) DO
          pstack[psptr][k] := pname[k]; INC(k)
        END;
        pstack[psptr][k] := 0X;
        plstack[psptr] := blklevel
      END
    END;
    IF prclevelFlag & ~incomm & ~instr & ~inchr THEN
      IF R.Match(line, s, prcenable, dummy) # Nil THEN
        prclevel := blklevel + 1
      END
    END
  END;
  REPEAT
    IF ~incomm & ~instr & ~inchr THEN
      blkeptr := R.Match(line, s, blkend, dummy);
      blksptr := R.Match(line, s, blkbeg, dummy);
      comptr := R.Match(line, s, combeg, dummy);
      acmptr := R.Match(line, s, acmbeg, dummy);
      strptr := R.Match(line, s, strbeg, dummy);
      chrptr := R.Match(line, s, chrbeg, dummy);
      IF (comptr # Nil) & Before(comptr, strptr) & Before(comptr, acmptr)
          & Before(comptr, chrptr) & Before(comptr, blksptr)
          & Before(comptr, blkeptr) THEN
        PutK(s, comptr - 1, FALSE);
        s := comptr; incomm := TRUE; comtype := Standard;
        IF s # 0 THEN RoffOut.String("\c") END;
        RoffOut.String("\c"); RoffOut.Ln; RoffOut.String("'+C"); RoffOut.Ln
      ELSIF (acmptr # Nil) & Before(acmptr, strptr) & Before(acmptr, chrptr)
          & Before(acmptr, blksptr) & Before(acmptr, blkeptr) THEN
        PutK(s, acmptr - 1, FALSE);
        s := acmptr; incomm := TRUE; comtype := Alternate;
        IF s # 0 THEN RoffOut.String("\c") END;
        RoffOut.String("\c"); RoffOut.Ln; RoffOut.String("'+C"); RoffOut.Ln
      ELSIF (strptr # Nil) & Before(strptr, chrptr) & Before(strptr, blksptr)
          & Before(strptr, blkeptr) THEN
        PutK(s, strptr - 1, FALSE);
        s := strptr; instr := TRUE
      ELSIF (chrptr # Nil) & Before(chrptr, blksptr) & Before(chrptr, blkeptr) THEN
        PutK(s, chrptr - 1, FALSE);
        s := chrptr; inchr := TRUE
      ELSIF (blkeptr # Nil) & Before(blkeptr, blksptr) THEN
        IF prclevelFlag & (prclevel = blklevel) THEN prclevel := -1 END;
        PutK(s, blkeptr - 1, FALSE);
        s := blkeptr;
        DEC(blklevel);
        IF (psptr >= 0) & (plstack[psptr] >= blklevel) THEN
          (* the end of the procedure *)
          IF s # 0 THEN RoffOut.String("\c") END;
          RoffOut.String("\c"); RoffOut.Ln; RoffOut.String("'-F"); RoffOut.Ln;
          blklevel := plstack[psptr];
          DEC(psptr);
          IF psptr >= 0 THEN prccont := TRUE ELSE psptr := -1 END
        END
      ELSIF blksptr # Nil THEN
        PutK(s, blksptr - 1, FALSE);
        s := blksptr;
        INC(blklevel)
      ELSE
        k := S.Length(line^);
        PutK(s, k - 1, FALSE); s := k
      END
    ELSIF incomm THEN
      comptr := R.Match(line, s, comend, dummy);
      acmptr := R.Match(line, s, acmend, dummy);
      IF (comtype = Standard) & (comptr # Nil) THEN
        PutK(s, comptr - 1, TRUE); s := comptr;
        incomm := FALSE;
        RoffOut.String("\c"); RoffOut.Ln; RoffOut.String("'-C"); RoffOut.Ln
      ELSIF (comtype = Alternate) & (acmptr # Nil) THEN
        PutK(s, acmptr - 1, TRUE); s := acmptr;
        incomm := FALSE;
        RoffOut.String("\c"); RoffOut.Ln; RoffOut.String("'-C"); RoffOut.Ln
      ELSE
        k := S.Length(line^); PutK(s, k - 1, TRUE); s := k
      END
    ELSIF instr THEN
      strptr := R.Match(line, s, strend, dummy);
      IF strptr # Nil THEN
        PutK(s, strptr - 1, TRUE); s := strptr; instr := FALSE
      ELSE
        k := S.Length(line^); PutK(s, k - 1, TRUE); s := k
      END
    ELSE (* inchr *)
      chrptr := R.Match(line, s, chrend, dummy);
      IF chrptr # Nil THEN
        PutK(s, chrptr - 1, TRUE); s := chrptr; inchr := FALSE
      ELSE
        k := S.Length(line^); PutK(s, k - 1, TRUE); s := k
      END
    END
  UNTIL line[s] = 0X
END PutScp;

(* The keywords, kw split at blanks and tabs *)
PROCEDURE SplitKeywords(kw: S.String);
  VAR i, j: LONGINT; n: Strings; k: LONGINT;
BEGIN
  NEW(keywds, 16); nkeywds := 0; i := 0;
  LOOP
    WHILE (kw[i] = " ") OR (kw[i] = 9X) DO INC(i) END;
    IF kw[i] = 0X THEN EXIT END;
    j := i;
    WHILE (kw[j] # " ") & (kw[j] # 9X) & (kw[j] # 0X) DO INC(j) END;
    IF nkeywds = LEN(keywds^) THEN
      NEW(n, 2 * LEN(keywds^));
      FOR k := 0 TO nkeywds - 1 DO n[k] := keywds[k] END;
      keywds := n
    END;
    keywds[nkeywds] := S.Sub(kw^, i, j - i); INC(nkeywds);
    i := j
  END
END SplitKeywords;

(* The language's entry of defsfile *)
PROCEDURE Language(defsfile, language: S.String);
  VAR i: INTEGER; kw, id: S.String;
BEGIN
  i := VgrindDefs.Get(defsfile^, language^);
  IF i = 0 THEN Fatal("no entry for language ", language^)
  ELSIF i < 0 THEN Fatal("cannot find vgrindefs file ", defsfile^)
  END;
  kw := VgrindDefs.Str("kw");
  IF kw = NIL THEN nokeyw := TRUE ELSE SplitKeywords(kw) END;
  prcbeg := R.Convert(VgrindDefs.Str("pb"));
  combeg := R.Convert(VgrindDefs.Str("cb"));
  comend := R.Convert(VgrindDefs.Str("ce"));
  acmbeg := R.Convert(VgrindDefs.Str("ab"));
  acmend := R.Convert(VgrindDefs.Str("ae"));
  strbeg := R.Convert(VgrindDefs.Str("sb"));
  strend := R.Convert(VgrindDefs.Str("se"));
  blkbeg := R.Convert(VgrindDefs.Str("bb"));
  blkend := R.Convert(VgrindDefs.Str("be"));
  chrbeg := R.Convert(VgrindDefs.Str("lb"));
  chrend := R.Convert(VgrindDefs.Str("le"));
  prcenable := R.Convert(VgrindDefs.Str("px"));
  id := VgrindDefs.Str("id");
  IF id = NIL THEN id := S.New("_") END;
  R.idchars := id;
  R.onecase := VgrindDefs.Flag("oc");
  toplex := VgrindDefs.Flag("tl");
  prclevelFlag := VgrindDefs.Flag("pl")
END Language;

(* ".ds =M": when r's file was last modified, as the C's ctime gives
   it, less its weekday and seconds *)
PROCEDURE Modified(r: RoffInput.Reader);
  VAR info: UnixFiles.Info; err: UnixErrors.Error; d: DpostDate.Date;
    t: ARRAY 64 OF CHAR; secs: HUGEINT; i: LONGINT;
BEGIN
  secs := 0;
  IF RoffInput.FileStatus(r, info, err) THEN secs := info.modified END;
  DpostDate.At(d, secs, FALSE);
  DpostDate.Ctime(d, t);
  RoffOut.String(".ds =M ");
  FOR i := 4 TO 15 DO RoffOut.Char(t[i]) END;
  RoffOut.Char(" ");
  i := 20;
  WHILE t[i] # 0X DO RoffOut.Char(t[i]); INC(i) END;
  RoffOut.Ln
END Modified;

(* One file, fname "" for standard input *)
PROCEDURE File(r: RoffInput.Reader; fname-: ARRAY OF CHAR; VAR needbp: BOOLEAN);
  VAR len: LONGINT; i: INTEGER;
BEGIN
  incomm := FALSE; instr := FALSE; inchr := FALSE; R.escaped := FALSE;
  blklevel := 0; prclevel := -1;
  FOR i := 0 TO PSMax - 1 DO pstack[i][0] := 0X; plstack[i] := 0 END;
  psptr := -1;
  RoffOut.String("'-F"); RoffOut.Ln;
  IF ~filter THEN
    RoffOut.String(".ds =F "); RoffOut.String(fname); RoffOut.Ln;
    IF needbp THEN
      needbp := FALSE;
      RoffOut.String(".()"); RoffOut.Ln; RoffOut.String(".bp"); RoffOut.Ln
    END;
    Modified(r);
    RoffOut.String("'wh 0 vH"); RoffOut.Ln;
    RoffOut.String("'wh -1i vF"); RoffOut.Ln
  END;
  IF needbp & filter THEN
    needbp := FALSE;
    RoffOut.String(".()"); RoffOut.Ln; RoffOut.String(".bp"); RoffOut.Ln
  END;
  WHILE RoffInput.ReadLine(r, line, len) DO
    IF line[len - 1] # 0AX THEN  (* #2b *)
      IF len + 1 >= LEN(line^) THEN line := S.Concat(line^, " ") END;
      line[len] := 0AX; line[len + 1] := 0X
    END;
    IF line[0] = 0CX THEN RoffOut.String(".bp"); RoffOut.Ln END;
    IF line[0] = "." THEN
      RoffOut.String(line^);
      IF (line[1] = "v") & (line[2] = "S") THEN pass := TRUE END;
      IF (line[1] = "v") & (line[2] = "E") THEN pass := FALSE END
    ELSE
      prccont := FALSE;
      IF ~filter OR pass THEN PutScp ELSE RoffOut.String(line^) END;
      IF prccont & (psptr >= 0) THEN
        RoffOut.String("'FC "); RoffOut.String(pstack[psptr]); RoffOut.Ln
      END
    END
  END;
  needbp := TRUE
END File;

PROCEDURE Main;
  VAR args: Strings; a, n, i: LONGINT; v: HUGEINT; arg, defsfile,
    language: S.String; r, stdin: RoffInput.Reader; err: UnixErrors.Error;
    needbp: BOOLEAN; c: INTEGER;
BEGIN
  n := RoffArgs.count - 1;
  NEW(args, n + 1);
  FOR i := 0 TO n - 1 DO args[i] := RoffArgs.Get(SHORT(i + 1)) END;
  a := 0;
  defsfile := RoffData.vgrindefs;
  language := S.New("c");
  LOOP
    IF (n <= 0) OR (args[a][0] # "-") THEN EXIT END;
    arg := args[a];
    CASE arg[1] OF
    | 0X: EXIT
    | "2":
      twocol := TRUE; RoffOut.String("'nr =2 1"); RoffOut.Ln
    | "d":
      IF n = 1 THEN Fatal("missing argument to option ", "-d") END;
      defsfile := args[a + 1]; INC(a); DEC(n)
    | "f":
      filter := TRUE;
      (* "-" for standard input at the end, in -f's place *)
      FOR i := 0 TO n - 2 DO args[a + i] := args[a + i + 1] END;
      args[a + n - 1] := S.New("-")
    | "h":
      RoffOut.String("'ds =H");
      IF n > 1 THEN
        RoffOut.Char(" "); RoffOut.String(args[a + 1]^); INC(a); DEC(n)
      END;
      RoffOut.Ln
    | "l": language := S.Sub(arg^, 2, S.Length(arg^) - 2)
    | "n": nokeyw := TRUE
    | "s":
      (* digit by digit, whatever the bytes, in the C's 32 bits *)
      v := 0; i := 2;
      WHILE arg[i] # 0X DO
        c := ORD(arg[i]);
        IF c >= 80H THEN DEC(c, 100H) END;
        v := (v * 10 + c - ORD("0")) MOD 100000000H; INC(i)
      END;
      IF v >= 80000000H THEN v := v - 100000000H END;
      RoffOut.String("'nr vP "); RoffOut.Int(v); RoffOut.Ln
    | "t": tabsize := 4
    | "x":
      doindex := TRUE;
      args[a] := S.New("-n")  (* -x is -n too *)
    ELSE
      Fatal("bad option ", arg^)
    END;
    IF (arg[1] # "f") & (arg[1] # "x") THEN INC(a); DEC(n) END
  END;

  Language(defsfile, language);

  RoffOut.String("'vI"); RoffOut.Ln;
  IF ~filter THEN RoffOut.String("'vS"); RoffOut.Ln END;
  IF doindex THEN
    IF twocol THEN
      RoffOut.String("'ta 2.5i 2.75i 4.0iR"); RoffOut.Ln;
      RoffOut.String("'in .25i"); RoffOut.Ln
    ELSE
      RoffOut.String("'ta 4i 4.25i 5.5iR"); RoffOut.Ln;
      RoffOut.String("'in .5i"); RoffOut.Ln
    END
  END;

  needbp := FALSE; stdin := NIL;
  WHILE n > 0 DO
    arg := args[a]; INC(a); DEC(n);
    IF S.Equal(arg^, "-") THEN
      (* one Reader for every "-": a second reads what is left *)
      IF stdin = NIL THEN stdin := RoffInput.OpenStdin("") END;
      File(stdin, "", needbp)
    ELSE
      IF ~RoffInput.Open(arg^, r, err) THEN
        Fatal(err.text, "")
      END;
      File(r, arg^, needbp);
      RoffInput.Close(r)
    END
  END;

  IF ~filter THEN RoffOut.String("'vE"); RoffOut.Ln END;
  RoffDiag.Exit(0)
END Main;

BEGIN
  nokeyw := FALSE; doindex := FALSE; twocol := FALSE; filter := FALSE;
  pass := FALSE; prccont := FALSE; tabsize := 8; comtype := Standard;
  psptr := -1; blklevel := 0; prclevel := -1;
  nkeywds := 0; NEW(keywds, 1);
  NEW(line, 128); pname := S.New("");
  Main
END vfontedpr.
