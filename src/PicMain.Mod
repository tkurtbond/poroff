MODULE PicMain;
(* PicMain: pic's reading of its input files, line by line, copying
   what is outside the pictures and parsing each picture, main.c's
   getdata and reset.

   Ported from heirloom-doctools' pic/main.c at 2e9b0c6, under its
   licence, the Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE).
   Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)main.c	1.6 (gritter) 12/5/05

   What the C does, which this keeps:
   - A line is read whole, and the picture's own lines are then read
     from the same file by the lexer, so a picture begins on the line
     after ".PS", and the lines after its ".PE" are read here again.
   - ".lf N name" sets the line and the file's name, and is written
     out; ".lf" with no number written so keeps the number the last
     ".lf" of this file gave.
   - A line beginning "." is copied unless its first word (after blanks
     and tabs) begins "PS": ".PSfoo" begins a picture. ".PS <file"
     reads the file in its place, the "<" looked for from the line's
     fourth byte on, wherever "PS" was.
   - A line is copied up to its first NUL, as fputs copies it.

   What it fixes (decision 11): ".lf" with no number as the file's
   first gave what the stack held (0 here); ".PS <" with no name tried
   the last name read by ".lf" or ".PS <", or what the heap held (here
   it is the name "", which can't be opened); and a file ".PS <" could
   not open crashed pic when the message read the rest of its line
   (here the message has no rest of the line). *)

IMPORT RoffInput, RoffOut, RoffStrings, UnixErrors, PicInput, PicSym;

TYPE
  Str = RoffStrings.String;

VAR
  parse*: PROCEDURE;  (* yyparse, the picture's tokens read *)
  codegen*: BOOLEAN;  (* the picture is to be written *)
  anyerr*: INTEGER;  (* pictures with errors, pic's exit status *)
  version*: ARRAY 48 OF CHAR;  (* version.c's, which -d and -V print:
    the C this is ported from *)

(* reset: the state of the last picture gone *)
PROCEDURE Reset;
BEGIN
  codegen := FALSE; PicInput.synerr := FALSE;
  PicSym.nstack := 0
END Reset;

(* the word at line[i], after white space, as sscanf's "%s" reads it,
   or NIL if there is none *)
PROCEDURE Word(line-: ARRAY OF CHAR; i: LONGINT): Str;
VAR j: LONGINT;
BEGIN
  WHILE RoffStrings.IsSpace(line[i]) DO INC(i) END;
  j := i;
  WHILE (line[j] # 0X) & ~RoffStrings.IsSpace(line[j]) DO INC(j) END;
  IF j = i THEN RETURN NIL END;
  RETURN RoffStrings.Sub(line, i, j - i)
END Word;

(* getdata: the current file read, its pictures parsed *)
PROCEDURE GetData*;
VAR line, name, msg: Str; len, i, j: LONGINT; ln, n: INTEGER; f: PicInput.Infile;
  err: UnixErrors.Error; r: RoffInput.Reader;
BEGIN
  ln := 0;
  PicInput.files[0].lineno := 0;
  PicInput.PrintLf(1, PicInput.files[0].name);
  line := NIL;
  WHILE RoffInput.ReadLine(PicInput.files[0].reader, line, len) DO
    INC(PicInput.files[0].lineno);
    IF (line[0] = ".") & (line[1] = "l") & (line[2] = "f") THEN
      (* sscanf "%d %s": with no number, ln is the last one's *)
      j := 3; n := RoffStrings.Strtol(line^, j);
      name := NIL;
      IF j > 3 THEN ln := n; name := Word(line^, j) END;
      PicInput.files[0].lineno := ln;
      IF name # NIL THEN
        PicInput.files[0].name := name;
        PicInput.PrintLf(ln, name)
      ELSE
        PicInput.PrintLf(ln, NIL)
      END
    ELSIF line[0] = "." THEN
      i := 1;
      WHILE (line[i] = " ") OR (line[i] = 09X) DO INC(i) END;
      IF (line[i] # "P") OR (line[i + 1] # "S") THEN
        RoffOut.String(line^)
      ELSE
        i := 3;
        WHILE line[i] = " " DO INC(i) END;
        IF line[i] = "<" THEN
          (* the file named read in the picture's place *)
          name := Word(line^, i + 1);
          IF name = NIL THEN name := RoffStrings.New("") END;
          f := PicInput.files[0];
          IF ~RoffInput.Open(name^, r, err) THEN
            PicInput.files[0].reader := NIL;
            PicInput.errno := err.code;
            msg := RoffStrings.Concat("can't open ", name^);
            PicInput.Fatal(msg^)
          END;
          PicInput.files[0].reader := r; PicInput.files[0].name := name;
          GetData;
          RoffInput.Close(r);
          PicInput.files[0] := f;
          PicInput.PrintLf(f.lineno, f.name)
        ELSE
          Reset;
          parse;
          IF PicInput.synerr THEN INC(anyerr) END;
          PicInput.PrintLf(PicInput.files[0].lineno + 1, NIL);
          RoffOut.Flush
        END
      END
    ELSE
      RoffOut.String(line^)
    END
  END
END GetData;

BEGIN
  parse := NIL; codegen := FALSE; anyerr := 0;
  version := "version July 5, 1993 5.10 (gritter) 12/25/06";
  version[20] := 09X
END PicMain.
