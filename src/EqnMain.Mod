MODULE EqnMain;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* EqnMain: the command of eqn, troff's preprocessor for mathematics,
   and of neqn, nroff's, turning each equation, between .EQ and .EN or
   between the in-line delimiters, into the strings and registers troff
   or nroff sets it with. eqn's and neqn's main modules call Main
   (PLAN.md, Phase 10.1, chunk 3, #3a), neqn's with EqnIo.SetNeqn's
   half-lines, fonts and reserved words.

   Ported from heirloom-doctools' eqn/io.c (main, eqn, getline,
   do_inline, setfile), at 2e9b0c6, under its licence, the Regents of
   the University of California's (LICENSE.d/BERKELEY.LICENSE). Its
   headers:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "io.c	1.6	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)io.c	1.13 (gritter) 1/13/08

	Changes Copyright (c) 2014 Carsten Kunze (carsten.kunze at arcor.de)

   What the C does, which this keeps:
   - Options come first, each a word of its own: -dxy the in-line
     delimiters, -sN the size, -pN the change of size for sub- and
     superscripts, -fF the font, -e no equation set (only its strings
     made), -r ignored, and any other letter the debugging trace.
     A "-" alone ends them, and is a file, standard input.
   - A line is read to its newline, and also to the left delimiter
     when it is not escaped (by a backslash, or inside \( or \[ after
     one).
   - A delimiter of 0X (none set) is a NUL in the text.

   What it fixes (decision 11): "-d" alone reads its second delimiter
   past the end of the word; here it is 0X. ".EN" followed by text and
   then the end of the input wrote 0FFX for ever; here the text is
   copied up to the end, and a newline written (the user's #2a,
   2026-12-13).

   What it changes (the user's choices, 2026-12-13, as GNU eqn does):
   a last line with no newline is read as if it had one. The C drops
   it (#4b), or in in-line text writes the end's byte, 0FFX (#3b).
   The in-line delimiters are whole UTF-8 characters (#1b, EqnIo). *)

IMPORT EqnIo, EqnLex, EqnParse, RoffArgs, RoffDiag, RoffStrings;

CONST
  Inline = -2;  (* Getline's line ended by the left delimiter *)

TYPE
  String = EqnIo.String;

VAR
  in: String;  (* the line *)

(* in[n] := c, in grown as it must be *)
PROCEDURE Put(n, c: INTEGER);
  VAR b: String; i: INTEGER;
BEGIN
  IF n >= LEN(in^) THEN
    NEW(b, 2 * LEN(in^));
    FOR i := 0 TO SHORT(LEN(in^)) - 1 DO b[i] := in[i] END;
    in := b
  END;
  in[n] := CHR(c MOD 100H)
END Put;

(* getline: the next line in in, what ended it the result: a newline,
   Inline (the left delimiter, read whole and left out), or Eof *)
PROCEDURE Getline(): INTEGER;
  VAR c, n, par: INTEGER; esc, brack, left: BOOLEAN;
BEGIN
  n := 0; esc := FALSE; par := 0; brack := FALSE; left := FALSE;
  LOOP
    c := EqnIo.Gtc();
    Put(n, c); INC(n);
    IF c = ORD("\") THEN esc := TRUE
    ELSE
      IF (c = 0AH) OR (c = EqnIo.Eof) THEN
        (* a newline made the left delimiter (-d) still is one, as in
           the C, if not escaped *)
        left := (c = 0AH) & ~esc & EqnIo.AtLeft(c);
        EXIT
      END;
      IF ~esc & (par = 0) & ~brack & EqnIo.AtLeft(c) THEN
        left := TRUE; EXIT
      END;
      IF par > 0 THEN DEC(par) END;
      IF brack & (c = ORD("]")) THEN brack := FALSE END;
      IF esc THEN
        IF (c = ORD("*")) OR (c = ORD("f")) OR (c = ORD("g")) OR
            (c = ORD("k")) OR (c = ORD("n")) OR (c = ORD("P")) OR
            (c = ORD("V")) OR (c = ORD("Y")) THEN
          (* the name after it is escaped too *)
        ELSIF c = ORD("(") THEN INC(par, 2)
        ELSIF c = ORD("[") THEN brack := TRUE
        ELSE esc := FALSE
        END
      END
    END
  END;
  IF left THEN DEC(n); c := Inline
  ELSIF c = EqnIo.Eof THEN
    DEC(n);
    (* a last line with no newline is ended by one (#3b, #4b) *)
    IF n > 0 THEN Put(n, 0AH); INC(n); c := 0AH END
  END;
  Put(n, 0);
  RETURN c
END Getline;

(* do_inline: the equations of a line, between the delimiters, and the
   text around them, in a string set at the line's end *)
PROCEDURE DoInline;
  VAR ds: INTEGER;
BEGIN
  EqnIo.Str(".nr 99 \n(.s"); EqnIo.Ln; EqnIo.Str(".nr 98 \n(.f"); EqnIo.Ln;
  EqnIo.Str(".if \n(.X .nrf 99 \n(.s"); EqnIo.Ln;
  ds := EqnIo.Oalloc();
  EqnIo.Str(".rm "); EqnIo.Int(ds); EqnIo.Str(" "); EqnIo.Ln;
  REPEAT
    IF in[0] # 0X THEN
      EqnIo.Str(".as "); EqnIo.Int(ds); EqnIo.Str(' "'); EqnIo.Str(in^);
      EqnIo.Ln
    END;
    EqnIo.Init;
    EqnParse.Parse;
    IF EqnIo.eqnreg > 0 THEN
      EqnIo.Str(".as "); EqnIo.Int(ds); EqnIo.Str(" \*(");
      EqnIo.Int(EqnIo.eqnreg); EqnIo.Ln;
      EqnIo.Ofree(EqnIo.eqnreg)
    END;
    EqnIo.Str(".ps \n(99"); EqnIo.Ln; EqnIo.Str(".ft \n(98"); EqnIo.Ln
  UNTIL Getline() # Inline;
  IF in[0] # 0X THEN
    EqnIo.Str(".as "); EqnIo.Int(ds); EqnIo.Str(' "'); EqnIo.Str(in^)
  END;
  EqnIo.Str(".ps \n(99"); EqnIo.Ln; EqnIo.Str(".ft \n(98"); EqnIo.Ln;
  EqnIo.Str("\*("); EqnIo.Int(ds); EqnIo.Ln;
  EqnIo.Ofree(ds)
END DoInline;

(* a display, .EQ to .EN, the .EQ line written already *)
PROCEDURE Display(VAR done: BOOLEAN);
  VAR i, c: INTEGER;
BEGIN
  FOR i := 11 TO EqnIo.Registers - 1 DO EqnIo.used[i] := 0 END;
  EqnIo.Str(".nr 99 \n(.s"); EqnIo.Ln; EqnIo.Str(".nr 98 \n(.f"); EqnIo.Ln;
  EqnIo.Str(".if \n(.X .nrf 99 \n(.s"); EqnIo.Ln;
  EqnIo.markline := 0;
  EqnIo.Init;
  EqnParse.Parse;
  i := EqnIo.eqnreg;
  IF i > 0 THEN
    EqnIo.Str(".nr "); EqnIo.Int(i); EqnIo.Str(" \w'\*("); EqnIo.Int(i);
    EqnIo.Str("'"); EqnIo.Ln;
    EqnIo.Str(".nr MK "); EqnIo.Int(EqnIo.markline); EqnIo.Ln;  (* for -ms *)
    EqnIo.Str(".if "); EqnIo.Int(EqnIo.eqnht); EqnIo.Str(">\n(.v .ne ");
    EqnIo.Int(EqnIo.eqnht); EqnIo.Str("u"); EqnIo.Ln;
    EqnIo.Str(".rn "); EqnIo.Int(i); EqnIo.Str(" 10"); EqnIo.Ln;
    IF ~EqnIo.noeqn THEN EqnIo.Str("\*(10"); EqnIo.Ln END
  END;
  EqnIo.Str(".ps \n(99"); EqnIo.Ln; EqnIo.Str(".ft \n(98"); EqnIo.Ln;
  EqnIo.Str(".EN");
  done := EqnIo.lastchar = EqnIo.Eof;
  IF done THEN EqnIo.Ln
  ELSE
    (* the rest of the .EN line *)
    c := EqnIo.lastchar;
    WHILE (c # 0AH) & (c # EqnIo.Eof) DO EqnIo.Chr(c); c := EqnIo.Gtc() END;
    EqnIo.Ln
  END
END Display;

(* eqn: the input copied, with its equations set *)
PROCEDURE Run;
  VAR type, i: INTEGER; done: BOOLEAN;
BEGIN
  done := FALSE;
  REPEAT
    type := Getline();
    IF type = EqnIo.Eof THEN done := TRUE
    ELSE
      EqnIo.eqline := EqnIo.linect;
      IF type = Inline THEN DoInline
      ELSIF in[0] = "." THEN
        EqnIo.Str(in^);
        i := 1;
        WHILE (in[i] = " ") OR (in[i] = 9X) DO INC(i) END;
        IF (in[i] = "E") & (in[i + 1] = "Q") THEN Display(done) END
      ELSE
        EqnIo.Str(in^)
      END
    END
  UNTIL done
END Run;

(* setfile: the options, and the files *)
PROCEDURE Options;
  VAR a, n, i: INTEGER; arg: String; files: EqnIo.Strings;

  (* arg[k], 0X past its end *)
  PROCEDURE At(k: INTEGER): INTEGER;
  BEGIN
    IF k <= RoffStrings.Length(arg^) THEN RETURN EqnIo.Signed(arg[k])
    ELSE RETURN 0
    END
  END At;

BEGIN
  a := 1;
  LOOP
    IF a >= RoffArgs.count THEN EXIT END;
    arg := RoffArgs.Get(a);
    IF arg[0] # "-" THEN EXIT END;
    CASE arg[1] OF
    | "d": EqnIo.SetDelimiters(arg^, 2)
    | "s": EqnIo.gsize := SHORT(EqnIo.Atof(arg^, 2))
    | "p": EqnIo.deltaps := SHORT(EqnIo.Atof(arg^, 2))
    | "f": EqnIo.gfont := At(2)
    | "e": EqnIo.noeqn := TRUE
    | "r":
    | 0X: EXIT
    ELSE EqnIo.dbg := TRUE
    END;
    INC(a)
  END;
  n := RoffArgs.count - a;
  IF n = 0 THEN  (* standard input *)
    NEW(files, 1); files[0] := RoffStrings.New("-")
  ELSE
    NEW(files, n);
    FOR i := 0 TO n - 1 DO files[i] := RoffArgs.Get(a + i) END
  END;
  EqnIo.SetFiles(files)
END Options;

(* main: eqn's command, or with neqn neqn's *)
PROCEDURE Main*(neqn: BOOLEAN);
  VAR name: String;
BEGIN
  name := RoffArgs.Get(0);
  name := RoffStrings.Basename(name^);
  EqnIo.SetName(name^);
  IF neqn THEN EqnIo.SetNeqn END;
  EqnLex.InitTables;
  NEW(in, 128);
  Options;
  Run;
  RoffDiag.Exit(0)
END Main;

END EqnMain.
