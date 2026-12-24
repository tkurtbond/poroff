MODULE soelim;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* soelim: copies troff input, putting in place of each ".so file" at
   the start of a line the contents of the file, recursively.

   Ported from heirloom-doctools' soelim/soelim.c (main, process), at
   2e9b0c6, under its licence, the Regents of the University of
   California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "soelim.c	1.3	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps, including what its manual page
   doesn't say:
   - There are no options: every argument is a file, "-" standard
     input, which is read when there are none. A file that can't be
     opened gets perror's message, and soelim goes on; it always exits
     0.
   - ".so" is seen only at the start of a line, any blanks and tabs
     after it are dropped, and the name runs to a blank, a tab, a
     newline or the end. Whatever ends the name is dropped too, and the
     rest of the line is read as though it began a line: ".so a .so b"
     includes a, then b, and the newline after a name is never copied.
   - ".so" with no name is copied as ".so", without the blanks after
     it. A file named that can't be opened is copied as ".so <name>"
     and a newline, after the message.
   - ".so -" reads standard input, from where it was left. *)

IMPORT UnixErrors, RoffInput, RoffOut, RoffDiag, S := RoffStrings,
  RoffArgs;

CONST
  StdinName = "-";
  Eof = -1;

VAR
  (* the one standard input, so that every "-" reads on from where the
     last stopped, as the C's stdin does *)
  stdin: RoffInput.Reader;

(* The next byte of r, Eof at the end, as getc *)
PROCEDURE Getc(r: RoffInput.Reader): INTEGER;
  VAR ch: CHAR;
BEGIN
  IF RoffInput.Read(r, ch) THEN RETURN ORD(ch) END;
  RETURN Eof
END Getc;

(* Copies file to the output, with its .so's in place: FALSE if it
   can't be opened *)
PROCEDURE Process(file-: ARRAY OF CHAR): BOOLEAN;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; c: INTEGER;
    name, b: S.String; n, i: LONGINT; included: BOOLEAN;
BEGIN
  IF S.Equal(file, StdinName) THEN
    r := stdin
  ELSIF ~RoffInput.Open(file, r, err) THEN
    RoffDiag.Start; RoffDiag.String(err.text); RoffDiag.Ln; RoffDiag.End;
    RETURN FALSE
  END;
  NEW(name, 128);
  LOOP
    (* c begins a line, or what is read as one *)
    c := Getc(r);
    IF c = Eof THEN EXIT END;
    included := FALSE;
    IF c = ORD(".") THEN
      c := Getc(r);
      IF c # ORD("s") THEN
        RoffOut.Char(".")
      ELSE
        c := Getc(r);
        IF c # ORD("o") THEN
          RoffOut.String(".s")
        ELSE
          REPEAT c := Getc(r) UNTIL (c # ORD(" ")) & (c # 9);
          n := 0;
          WHILE (c # ORD(" ")) & (c # 9) & (c # 10) & (c # Eof) DO
            IF n + 1 >= LEN(name^) THEN
              NEW(b, 2 * LEN(name^));
              FOR i := 0 TO n - 1 DO b[i] := name[i] END;
              name := b
            END;
            name[n] := CHR(c); INC(n);
            c := Getc(r)
          END;
          IF n = 0 THEN
            RoffOut.String(".so")
          ELSE
            name[n] := 0X;
            IF ~Process(name^) THEN
              RoffOut.String(".so "); RoffOut.String(name^); RoffOut.Ln
            END;
            (* c, which ended the name, is dropped *)
            included := TRUE
          END
        END
      END
    END;
    IF ~included THEN
      (* c and the rest of the line, copied *)
      WHILE (c # Eof) & (c # 10) DO RoffOut.Char(CHR(c)); c := Getc(r) END;
      IF c = Eof THEN EXIT END;
      RoffOut.Char(0AX)
    END
  END;
  IF r # stdin THEN RoffInput.Close(r) END;
  RETURN TRUE
END Process;

VAR i: INTEGER; arg: S.String; ok: BOOLEAN;

BEGIN
  stdin := RoffInput.OpenStdin(StdinName);
  IF RoffArgs.count = 1 THEN
    ok := Process(StdinName)
  ELSE
    FOR i := 1 TO RoffArgs.count - 1 DO
      arg := RoffArgs.Get(i); ok := Process(arg^)
    END
  END;
  RoffDiag.Exit(0)
END soelim.
