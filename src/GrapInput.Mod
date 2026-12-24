MODULE GrapInput;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapInput: grap's input, a stack of sources (the files, the strings
   and definitions pushed back, the characters given back), with
   define, copy, thru and sh, and its messages.

   Ported from heirloom-doctools' grap/input.c (all of it) and the
   messages of grap/misc.c (FATAL, WARNING), at 2e9b0c6, under their
   licence, the Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE).
   Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)input.c	1.7 (gritter) 12/25/06

   It is pic's input.c, nearly, and this is PicInput, nearly; what
   differs is grap's.

   What the C does, which this keeps:
   - The sources are a stack of 50: a String is read to its end, and
     popped as soon as its last character is read; a Macro (a
     definition being expanded) puts $1 to $100 as Strings of its
     frame's arguments, and pops its frame at its end; a Char is the
     top of the pushback buffer (2000 characters), whichever it is; a
     Thru gives the newline that ends a line copied through a macro,
     and has the next line read; a Free is the then or else part of
     an if, done with. Below them all are the files, each pushed by
     main and never popped (so the 50th file named is "inputs nested
     too deep"); the input's file at its end ends grap ("end of file
     inside .G1/.G2"), and a file copy opened is popped.
   - Every character read by Input is kept in a ring of 200, and a
     character given back (Unput) is taken off it, so a message can
     show the context: the line read so far up to its last word, with
     every byte of it (chunk 1's #3b, below), ">>>", its last word
     (#1b, below), "<<<", the characters given back, and the rest of
     the line from the file (read so; see #2b, below). A message then
     pushes back "\n.G2\n", for safety.
   - An error is printed only if none was before it in the graph
     (synerr), and stops the graph's output (GrapMain): grap gives one
     error a graph.
   - A thru line is split into arguments at blanks and commas, a
     quoted one kept whole with its quotes, a backslash in it kept
     with the character after it; ".G2" or the until string as the
     first ends the thru; a 101st argument is "too many fields on
     input line".
   - errno: a message is followed, after its text, by perror's "???:
     " and the system's message only when a file named to copy didn't
     open (chunk 1's #4b, below).
   - A shell command is run by sh -c, as written (chunk 1's #2b,
     below).
   - -d (dbg) traces, on standard output, the definitions and the
     arguments, every source pushed and popped, and every character
     read.

   What it fixes (decision 11):
   - The C's error, when its stack of sources or its pushback is full,
     pushes "\n.G2\n" (eprint) onto the full stack, which errs again,
     over and over, writing past the stack until grap crashes; and the
     pushback's error printed a character past its end. Here the
     message is printed once, and grap exits.
   - The context's line, when no newline is in the ring before it,
     began a byte before the ring; here it begins at the ring's start.
     When the file has nothing left, the C prints the ring as an
     earlier line left it, to its first NUL or past its end; here
     nothing. A run of newlines at the ring's end is skipped up to its
     end at most.
   - A definition's arguments past the hundredth were written past
     their table; here they are read and dropped. The arguments of a
     frame were copied into its 1000 bytes unchecked; here each
     argument is a string of its own.
   - A file copied thru a macro that ends inside a line ended the thru
     (thrudef NULL) and then expanded that line through NULL, which
     crashed; here the line is expanded through the macro it began
     with, as if the file ended with a newline.
   - copy's files have no fixed bound (the C's 10 were not checked),
     and neither has a shell command (its 1000 bytes were).
   - -d's trace of a file pushed took its name for its record, and
     printed what that pointed to, or crashed; here it prints the
     name.

   What it changes, by the user's choices of 2026-12-14 (PLAN.md,
   Phase 12):
   - #1b: a WARNING is "grap: warning: s near file:line", with no
     context, and the graph goes on, as pic's #7b; the C gave it as an
     error, which gave the graph up.
   - #2b: after a syntax error the graph is given up through its
     ".G2" (Abandon, and GrapMain's GiveUp); the context's rest of the
     line is not read past the input file's ".G2", and is counted as
     a line read.

   And by the user's choices of 2026-12-14 for Phase 12.1, chunk 1:
   - #1b: the context prints the last word read between ">>>" and
     "<<<", as pic's does; the C's loop for it began where the first
     stopped, so printed nothing.
   - #2b: a shell command is given to sh -c as written. The C wrote
     each single quote '\'' "to protect interior quotes": in plan9's
     grap, which it comes from, the command was wrapped in rc -c
     '...'; heirloom's dropped the wrapper and kept the quoting, which
     broke a command with a quote in it.
   - #3b: the context prints every byte of the line, as pic's does;
     the C printed only those isprint passed.
   - #4b: perror's line follows only "can't open file"; the C printed
     it whenever errno was set, by grap.defines that didn't open, or
     a function's argument or result out of range. *)

IMPORT UnixErrors, UnixProcesses, RoffStrings, RoffInput, RoffOut, RoffDiag,
  GrapSym, GrapTables, GrapOut;

CONST
  (* the sources' types *)
  None = 0; String* = 1; Macro* = 2; File* = 4; Char* = 8; Thru* = 16;
  Free* = 32;

  MaxSrc = 50;
  PbSize = 2000;
  EbSize = 200;
  MaxArgs* = 100;
  MaxFrames = 10;
  ErrMax = 4095;  (* verror's errbuf, less its NUL *)
  Nl = 0AX; Tab = 09X;
  Shell = "sh";
  AtBol = 0; Dot = 1; DotG = 2; InLine = 3;  (* g2State's *)

TYPE
  Str = RoffStrings.String;

  Source = RECORD
    type: INTEGER;
    s: Str;  (* a String's, Macro's or Free's text; a File's name *)
    pos: LONGINT  (* where in s; a Char's place in pbuf *)
  END;

  Infile* = RECORD
    reader*: RoffInput.Reader;
    name*: Str;
    lineno*: INTEGER
  END;

  Infiles = POINTER TO ARRAY OF Infile;

  Frame = RECORD
    argstk: ARRAY MaxArgs OF Str
  END;

  (* a string being built *)
  Buffer = RECORD
    s: Str;
    len: LONGINT
  END;

VAR
  files*: Infiles;  (* infile *)
  cur*: INTEGER;  (* curfile, as an index into files *)
  synerr*: BOOLEAN;  (* an error given in this graph *)
  errno*: INTEGER;  (* the C's errno, for perror's line in a message *)
  sflag*: BOOLEAN;  (* -S: sh's commands not run *)
  thru*: BOOLEAN;  (* copying through a macro *)
  thrudef*: GrapSym.Obj;  (* the macro being copied through *)
  untilstr*: Str;  (* the line that ends a thru *)
  atBol*: BOOLEAN;  (* the input file's last character read in the
    graph ended a line, or none has been read *)
  fileG2*: BOOLEAN;  (* the input file's ".G2" line has been read in
    the graph: a graph given up skips no lines then *)
  ringOff*: BOOLEAN;  (* the lines main pushes before the first graph
    ("copy" of grap.defines, the file, "define pid") are being read:
    kept out of the ring until a character of the input file is read
    (the user's #1b of 2026-12-14). In the C they went into it, so an
    error's context was cut where the ring wrapped, which the
    install path's length and the pid's moved. *)

  src: ARRAY MaxSrc OF Source;
  srcp: INTEGER;
  inputSrc: INTEGER;  (* the input file's source, the last main pushed *)
  pbuf: ARRAY PbSize OF CHAR;
  pb: INTEGER;  (* the top of pbuf, -1 when empty *)
  ebuf: ARRAY EbSize OF CHAR;
  ep: INTEGER;
  begin: BOOLEAN;  (* a thru line is to be read before the next *)
  args: ARRAY MaxFrames OF Frame;
  argfp: INTEGER;
  newfile: Str;  (* copy's file *)
  exiting: BOOLEAN;  (* a FATAL message is being given *)
  shellbuf: Buffer;
  g2State: INTEGER;  (* how much of a ".G2" begins the input file's
    line: AtBol, Dot ("."), DotG (".G"), or InLine *)
  empty, g2String: Str;

(* Strings built a byte at a time *)

PROCEDURE Clear(VAR b: Buffer);
BEGIN
  IF b.s = NIL THEN NEW(b.s, 64) END;
  b.len := 0; b.s[0] := 0X
END Clear;

PROCEDURE Add(VAR b: Buffer; c: CHAR);
VAR t: Str; i: LONGINT;
BEGIN
  IF b.len + 1 >= LEN(b.s^) THEN
    NEW(t, 2 * LEN(b.s^));
    FOR i := 0 TO b.len - 1 DO t[i] := b.s[i] END;
    b.s := t
  END;
  b.s[b.len] := c; INC(b.len); b.s[b.len] := 0X
END Add;

(* The text, to its first NUL, as tostring copies it *)
PROCEDURE Text(VAR b: Buffer): Str;
BEGIN
  RETURN RoffStrings.New(b.s^)
END Text;

(* ".lf n f", or ".lf n" with no f, to standard output *)
PROCEDURE PrintLf*(n: INTEGER; f: Str);
BEGIN
  RoffOut.String(".lf "); RoffOut.Int(n);
  IF f # NIL THEN RoffOut.Char(" "); RoffOut.String(f^) END;
  RoffOut.Ln
END PrintLf;

PROCEDURE ^PushSrc*(type: INTEGER; s: Str);

(* c, read from the input file in a graph: atBol, and whether it
   makes a ".G2" line, as the lexer's rule reads one, kept *)
PROCEDURE Track(c: CHAR);
BEGIN
  IF c = Nl THEN g2State := AtBol
  ELSE
    CASE g2State OF
    | AtBol: IF c = "." THEN g2State := Dot ELSE g2State := InLine END
    | Dot: IF c = "G" THEN g2State := DotG ELSE g2State := InLine END
    | DotG:
      IF c = "2" THEN fileG2 := TRUE END;
      g2State := InLine
    | InLine:
    END
  END;
  atBol := g2State = AtBol
END Track;

(* A graph begun: its first line is next *)
PROCEDURE NewGraph*;
BEGIN
  g2State := AtBol; atBol := TRUE; fileG2 := FALSE
END NewGraph;

(* eprint: the context of a message, into the message begun *)
PROCEDURE Context;
VAR p, q, i: INTEGER; c: CHAR; r: RoffInput.Reader;
BEGIN
  p := ep - 1;
  IF (p > 0) & (ebuf[p] = Nl) THEN DEC(p) END;
  WHILE (p >= 0) & (ebuf[p] # Nl) DO DEC(p) END;
  IF p < 0 THEN p := 0  (* the C read the byte before ebuf *)
  ELSE WHILE (p < EbSize) & (ebuf[p] = Nl) DO INC(p) END
  END;
  RoffDiag.String(" context is"); RoffDiag.Ln; RoffDiag.Char(Tab);
  q := ep - 1;
  WHILE (q >= p) & (ebuf[q] # " ") & (ebuf[q] # Tab) & (ebuf[q] # Nl) DO
    DEC(q)
  END;
  (* every byte, and the last word between the marks, as pic's
     (chunk 1's #1b and #3b) *)
  WHILE p < q DO RoffDiag.Char(ebuf[p]); INC(p) END;
  RoffDiag.String(" >>> ");
  WHILE p < ep DO RoffDiag.Char(ebuf[p]); INC(p) END;
  RoffDiag.String(" <<< ");
  WHILE pb >= 0 DO RoffDiag.Char(pbuf[pb]); DEC(pb) END;
  (* fgets: the rest of the line, 199 bytes at most; none at the
     file's end (the C printed what an earlier line left). Not past
     the input file's ".G2", which ends the graph given up, and a line
     read is counted, so the ".lf" after the graph names the next line
     (#2b) *)
  r := files[cur].reader;
  IF (cur = 0) & fileG2 THEN r := NIL END;
  i := 0;
  WHILE (r # NIL) & (i < EbSize - 1) & RoffInput.Read(r, c) DO
    ebuf[i] := c; INC(i);
    IF cur = 0 THEN Track(c) END;
    IF c = Nl THEN
      INC(files[cur].lineno); ebuf[i] := 0X; i := EbSize  (* done *)
    END
  END;
  IF i < EbSize THEN ebuf[i] := 0X END;
  i := 0;
  WHILE (i < EbSize) & (ebuf[i] # 0X) DO RoffDiag.Char(ebuf[i]); INC(i) END;
  IF ~exiting THEN PushSrc(String, g2String) END;
  ep := 0
END Context;

(* s, to verror's 4095 bytes, into the message begun *)
PROCEDURE Text4095(s-: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (i < ErrMax) & (s[i] # 0X) DO
    RoffDiag.Char(s[i]); INC(i)
  END
END Text4095;

(* " near file:line", the line counted as the C counts it *)
PROCEDURE Near;
BEGIN
  RoffDiag.String(" near ");
  IF files[cur].name # NIL THEN RoffDiag.String(files[cur].name^)
  ELSE RoffDiag.String("(null)")
  END;
  RoffDiag.Char(":"); RoffDiag.Int(files[cur].lineno + 1); RoffDiag.Ln
END Near;

(* yyerror: s, where in the file, and the context, unless an error was
   given in this graph already; the graph is given up *)
PROCEDURE Error*(s-: ARRAY OF CHAR);
VAR err: UnixErrors.Error;
BEGIN
  IF synerr THEN RETURN END;
  RoffOut.Flush;
  RoffDiag.Begin;
  Text4095(s);
  IF errno > 0 THEN
    UnixErrors.SetSystem(err, errno, "???");
    RoffDiag.String(err.text); RoffDiag.Ln
  END;
  Near;
  Context;
  RoffDiag.End;
  synerr := TRUE; errno := 0
END Error;

(* FATAL: the message, and exit 1 *)
PROCEDURE Fatal*(s-: ARRAY OF CHAR);
BEGIN
  exiting := TRUE;
  Error(s);
  RoffDiag.Exit(1)
END Fatal;

(* WARNING: "grap: warning: s near file:line", and the graph goes on
   (the user's #1b of 2026-12-14: the C gave a warning as an error,
   which gave the graph up); none after an error in the graph, which
   is given up already; with no perror's line, which follows only
   "can't open file" (chunk 1's #4b) *)
PROCEDURE Warning*(s-: ARRAY OF CHAR);
BEGIN
  IF synerr THEN RETURN END;
  RoffOut.Flush;
  RoffDiag.Begin;
  RoffDiag.String("warning: ");
  Text4095(s);
  Near;
  RoffDiag.End;
  errno := 0
END Warning;

(* FATAL and WARNING of a message in two pieces *)
PROCEDURE Fatal2*(a-, b-: ARRAY OF CHAR);
VAR s: Str;
BEGIN
  s := RoffStrings.Concat(a, b); Fatal(s^)
END Fatal2;

PROCEDURE Warning2*(a-, b-: ARRAY OF CHAR);
VAR s: Str;
BEGIN
  s := RoffStrings.Concat(a, b); Warning(s^)
END Warning2;

(* -d's traces, on standard output as the C's printf writes them *)
PROCEDURE Trace(s-: ARRAY OF CHAR);
BEGIN
  RoffOut.String(s)
END Trace;

(* "%3d " *)
PROCEDURE Depth(n: INTEGER);
BEGIN
  IF n < 10 THEN RoffOut.String("  ") ELSIF n < 100 THEN RoffOut.Char(" ") END;
  RoffOut.Int(n); RoffOut.Char(" ")
END Depth;

(* "<s>" and a newline, s NIL printed as "(null)" *)
PROCEDURE Angled(s: Str);
BEGIN
  RoffOut.Char("<");
  IF s # NIL THEN RoffOut.String(s^) ELSE RoffOut.String("(null)") END;
  RoffOut.Char(">"); RoffOut.Ln
END Angled;

(* pushsrc: a new source, of type and text s (a File's name; a
   Char's is the top of pbuf) *)
PROCEDURE PushSrc*(type: INTEGER; s: Str);
BEGIN
  IF srcp + 1 >= MaxSrc THEN Fatal("inputs nested too deep") END;
  INC(srcp);
  src[srcp].type := type; src[srcp].s := s; src[srcp].pos := 0;
  IF type = Char THEN src[srcp].pos := pb END;
  IF GrapSym.dbg THEN
    RoffOut.Ln; Depth(srcp);
    CASE type OF
    | File:
      (* the C took the name for its file's record, and printed what
         its bytes pointed to, or crashed (decision 11) *)
      Trace("push file ");
      IF s # NIL THEN RoffOut.String(s^) ELSE RoffOut.String("(null)") END;
      RoffOut.Ln
    | Macro: Trace("push macro "); Angled(s)
    | Char:
      Trace("push char <"); RoffOut.Char(pbuf[pb]); Trace(">"); RoffOut.Ln
    | Thru: Trace("push thru"); RoffOut.Ln
    | String: Trace("push string "); Angled(s)
    | Free: Trace("push free "); Angled(s)
    END
  END
END PushSrc;

(* popsrc *)
PROCEDURE PopSrc;
BEGIN
  IF srcp <= 0 THEN Fatal("too many inputs popped") END;
  IF GrapSym.dbg THEN
    Depth(srcp);
    CASE src[srcp].type OF
    | File: Trace("pop file")
    | Macro: Trace("pop macro")
    | Char:
      (* what the place it was given back in holds now *)
      Trace("pop char <"); RoffOut.Char(pbuf[src[srcp].pos]); Trace(">")
    | Thru: Trace("pop thru")
    | String: Trace("pop string")
    | Free: Trace("pop free")
    END;
    RoffOut.Ln
  END;
  DEC(srcp)
END PopSrc;

(* pbstr: s, read next *)
PROCEDURE PbStr*(s: Str);
BEGIN
  PushSrc(String, s)
END PbStr;

(* if's part chosen, read next and dropped when done *)
PROCEDURE PushFree*(s: Str);
BEGIN
  PushSrc(Free, s)
END PushFree;

(* unput: c given back, read next *)
PROCEDURE Unput*(c: CHAR);
BEGIN
  IF pb + 1 >= PbSize THEN Fatal("pushback overflow") END;
  INC(pb);
  IF ~ringOff THEN
    DEC(ep);
    IF ep < 0 THEN ep := EbSize - 1 END
  END;
  pbuf[pb] := c;
  PushSrc(Char, NIL)
END Unput;

PROCEDURE ^ DoThru;

(* nextchar: the next character of the sources, not kept in the ring *)
PROCEDURE NextChar(): CHAR;
VAR c: CHAR; n: INTEGER; s: Str;
BEGIN
  LOOP
    CASE src[srcp].type OF
    | Free: PopSrc
    | Thru: begin := TRUE; PopSrc; RETURN Nl
    | Char:
      IF pb >= 0 THEN c := pbuf[pb]; DEC(pb); PopSrc; RETURN c END;
      PopSrc  (* "can't happen?": a message emptied the pushback *)
    | String:
      s := src[srcp].s; c := s[src[srcp].pos]; INC(src[srcp].pos);
      IF c = 0X THEN PopSrc
      ELSE
        IF s[src[srcp].pos] = 0X THEN PopSrc END;
        RETURN c
      END
    | Macro:
      s := src[srcp].s; c := s[src[srcp].pos]; INC(src[srcp].pos);
      IF c = 0X THEN
        DEC(argfp);
        IF argfp < 0 THEN argfp := 0; Fatal("argfp underflow") END;
        PopSrc
      ELSIF (c = "$") & (s[src[srcp].pos] >= "0") & (s[src[srcp].pos] <= "9") THEN
        n := 0;
        WHILE (s[src[srcp].pos] >= "0") & (s[src[srcp].pos] <= "9") DO
          IF n <= MaxArgs THEN
            n := 10 * n + ORD(s[src[srcp].pos]) - ORD("0")
          END;
          INC(src[srcp].pos)
        END;
        IF (n > 0) & (n <= MaxArgs) THEN
          PushSrc(String, args[argfp].argstk[n - 1])
        END
      ELSE RETURN c
      END
    | File:
      IF RoffInput.Read(files[cur].reader, c) THEN
        IF c = Nl THEN INC(files[cur].lineno) END;
        IF cur = 0 THEN Track(c); ringOff := FALSE END;
        RETURN c
      END;
      IF cur = 0 THEN Fatal("end of file inside .G1/.G2") END;
      RoffInput.Close(files[cur].reader); files[cur].reader := NIL;
      DEC(cur);
      PrintLf(files[cur].lineno, files[cur].name);
      PopSrc;
      thru := FALSE;  (* chicken out *)
      thrudef := NIL; untilstr := NIL
    | None: RETURN 0X
    END
  END
END NextChar;

(* input: the next character, kept in the ring for messages, after a
   thru line is read if one is due *)
PROCEDURE Input*(): CHAR;
VAR c: CHAR;
BEGIN
  IF thru & begin THEN DoThru; begin := FALSE END;
  c := NextChar();
  IF GrapSym.dbg THEN Trace(" <"); RoffOut.Char(c); Trace(">") END;
  IF ~ringOff THEN
    IF ep >= EbSize THEN ep := 0 END;
    ebuf[ep] := c; INC(ep)
  END;
  RETURN c
END Input;

(* -d's "arg f.n = <a>" for each of frame ap's arguments *)
PROCEDURE TraceArgs(ap, argcnt: INTEGER);
VAR i: INTEGER;
BEGIN
  IF GrapSym.dbg THEN
    FOR i := 0 TO argcnt - 1 DO
      IF i < MaxArgs THEN
        Trace("arg "); RoffOut.Int(ap); RoffOut.Char(".");
        RoffOut.Int(i + 1); Trace(" = "); Angled(args[ap].argstk[i])
      END
    END
  END
END TraceArgs;

(* do_thru: one line read, split into arguments, and the macro copied
   through pushed with them *)
PROCEDURE DoThru;
VAR c: CHAR; ap, argcnt, i: INTEGER; b: Buffer; def: GrapSym.Obj;

  (* the line's next character; when the file ends inside the line,
     NextChar has gone on to the input outside it, so that character
     is given back and the line ended there, as if by a newline *)
  PROCEDURE Next(): CHAR;
  VAR ch: CHAR;
  BEGIN
    IF ~thru THEN RETURN Nl END;
    ch := NextChar();
    IF ~thru THEN Unput(ch); ch := Nl END;
    RETURN ch
  END Next;

BEGIN
  ap := argfp + 1;
  IF ap >= MaxFrames THEN Fatal("arguments too deep") END;
  def := thrudef;
  argcnt := 0;
  c := NextChar();
  IF ~thru THEN Unput(c); RETURN END;  (* the file ended: thru is done *)
  WHILE c # Nl DO
    IF (c = " ") OR (c = Tab) THEN c := Next()
    ELSE
      IF argcnt >= MaxArgs THEN Fatal("too many fields on input line") END;
      Clear(b);
      IF c = '"' THEN
        REPEAT
          Add(b, c); c := Next();
          IF c = "\" THEN Add(b, c); Add(b, Next()); c := Next() END
        UNTIL (c = '"') OR (c = Nl);
        Add(b, '"');
        IF c = '"' THEN c := Next() END
      ELSE
        REPEAT Add(b, c); c := Next()
        UNTIL (c = " ") OR (c = Tab) OR (c = Nl) OR (c = ",");
        IF c = "," THEN c := Next() END
      END;
      args[ap].argstk[argcnt] := Text(b);
      INC(argcnt)
    END
  END;
  IF argcnt = 0 THEN PushSrc(Thru, NIL); RETURN END;  (* a blank line *)
  FOR i := argcnt TO MaxArgs - 1 DO args[ap].argstk[i] := empty END;
  TraceArgs(ap, argcnt);
  IF RoffStrings.Equal(args[ap].argstk[0]^, ".G2") THEN
    thru := FALSE; thrudef := NIL;
    PushSrc(String, g2String);
    RETURN
  END;
  IF (untilstr # NIL) & RoffStrings.Equal(args[ap].argstk[0]^, untilstr^) THEN
    thru := FALSE; thrudef := NIL; untilstr := NIL;
    RETURN
  END;
  PushSrc(Thru, NIL);
  IF GrapSym.dbg THEN Trace("do_thru pushing back "); Angled(def.val) END;
  argfp := ap;
  PushSrc(Macro, def.val)
END DoThru;

(* delimstr: the text between a delimiter and its match, after blanks
   and newlines; "{" is matched by "}", any other by itself, and a
   delimiter inside counts toward its match *)
PROCEDURE DelimStr*(what-: ARRAY OF CHAR): Str;
VAR c, delim, rdelim: CHAR; deep: INTEGER; b: Buffer;
BEGIN
  REPEAT delim := Input() UNTIL (delim # " ") & (delim # Tab) & (delim # Nl);
  IF delim = "{" THEN rdelim := "}" ELSE rdelim := delim END;
  deep := 1;
  Clear(b);
  LOOP
    c := Input();
    IF c = rdelim THEN
      DEC(deep);
      IF deep = 0 THEN EXIT END
    END;
    IF c = delim THEN INC(deep) END;
    Add(b, c)
  END;
  IF GrapSym.dbg THEN
    Trace("delimstr "); Trace(what); RoffOut.Char(" "); RoffOut.Char(delim);
    Trace(" <"); RoffOut.String(b.s^); Trace("> "); RoffOut.Char(delim);
    RoffOut.Ln
  END;
  RETURN Text(b)
END DelimStr;

(* -d's "installing s as `p'" *)
PROCEDURE TraceInstall(s-: ARRAY OF CHAR; p: Str);
BEGIN
  IF GrapSym.dbg THEN
    Trace("installing "); Trace(s); Trace(" as `"); RoffOut.String(p^);
    Trace("'"); RoffOut.Ln
  END
END TraceInstall;

(* definition: s defined as the delimited text that follows *)
PROCEDURE Definition*(s-: ARRAY OF CHAR);
VAR p: Str; stp: GrapSym.Obj;
BEGIN
  p := DelimStr("definition");
  stp := GrapSym.Lookup(s, FALSE);
  IF stp # NIL THEN
    IF stp.type # GrapTables.DEFNAME THEN
      Warning2(s, " used as variable and definition");
      RETURN
    END
  ELSE
    stp := GrapSym.Lookup(s, TRUE);
    stp.type := GrapTables.DEFNAME
  END;
  stp.val := p;
  TraceInstall(s, p)
END Definition;

(* getarg: one argument, to a "," or ")" outside parentheses, which is
   given back; quoted text is kept whole *)
PROCEDURE GetArg(): Str;
VAR c: CHAR; npar: INTEGER; b: Buffer;
BEGIN
  npar := 0; Clear(b);
  LOOP
    c := Input();
    IF (npar = 0) & ((c = ",") OR (c = ")")) THEN EXIT END;
    IF c = '"' THEN
      REPEAT Add(b, c); c := Input() UNTIL c = '"'
    ELSIF c = "(" THEN INC(npar)
    ELSIF c = ")" THEN DEC(npar)
    END;
    Add(b, c)
  END;
  Unput(c);
  RETURN Text(b)
END GetArg;

(* dodef: the arguments of a call of stp read, and its definition
   pushed *)
PROCEDURE DoDef*(stp: GrapSym.Obj);
VAR ap, argcnt, i: INTEGER; a: Str;
BEGIN
  ap := argfp + 1;
  IF ap >= MaxFrames THEN Fatal("arguments too deep") END;
  argcnt := 0;
  IF Input() # "(" THEN Fatal("disaster in dodef") END;
  LOOP
    a := GetArg();
    IF argcnt < MaxArgs THEN args[ap].argstk[argcnt] := a END;
    INC(argcnt);
    IF Input() = ")" THEN EXIT END
  END;
  FOR i := argcnt TO MaxArgs - 1 DO args[ap].argstk[i] := empty END;
  TraceArgs(ap, argcnt);
  argfp := ap;
  PushSrc(Macro, stp.val)
END DoDef;

(* copyfile, copydef, copyuntil: what copy is to do *)
PROCEDURE CopyFile*(s: Str);
BEGIN
  newfile := s
END CopyFile;

PROCEDURE CopyDef*(p: GrapSym.Obj);
BEGIN
  thrudef := p
END CopyDef;

PROCEDURE CopyUntil*(s: Str);
BEGIN
  untilstr := s
END CopyUntil;

(* addnewline: p, with a newline after it if it hasn't one *)
PROCEDURE AddNewline(p: Str): Str;
VAR n: LONGINT;
BEGIN
  n := RoffStrings.Length(p^);
  (* the C read before an empty p; here it gets its newline *)
  IF (n = 0) OR (p[n - 1] # Nl) THEN p := RoffStrings.Concat(p^, 0AX) END;
  RETURN p
END AddNewline;

(* copythru: the macro thru names, a definition s, or the body that s
   delimits, defined as "nameless" *)
PROCEDURE CopyThru*(s-: ARRAY OF CHAR): GrapSym.Obj;
VAR p: GrapSym.Obj; q: Str;
BEGIN
  p := GrapSym.Lookup(s, FALSE);
  IF p # NIL THEN
    IF p.type = GrapTables.DEFNAME THEN
      p.val := AddNewline(p.val);
      RETURN p
    END;
    Fatal2(s, " used as define and name")
  END;
  PbStr(RoffStrings.New(s));  (* its first character is the delimiter *)
  q := DelimStr("thru body");
  p := GrapSym.Lookup("nameless", TRUE);
  p.type := GrapTables.DEFNAME;
  p.val := AddNewline(q);
  TraceInstall("nameless", p.val);
  RETURN p
END CopyThru;

(* copy: input from copy's file begun, and the thru, if any *)
PROCEDURE Copy*;
VAR r: RoffInput.Reader; err: UnixErrors.Error; f: Infiles;
  i: INTEGER;
BEGIN
  IF newfile # NIL THEN
    IF ~RoffInput.Open(newfile^, r, err) THEN
      errno := err.code;
      Fatal2("can't open file ", newfile^)
    END;
    INC(cur);
    IF cur >= LEN(files^) THEN
      NEW(f, 2 * LEN(files^));
      FOR i := 0 TO cur - 1 DO f[i] := files[i] END;
      files := f
    END;
    files[cur].reader := r; files[cur].name := newfile;
    files[cur].lineno := 0;
    PrintLf(1, newfile);
    PushSrc(File, newfile);
    newfile := NIL
  END;
  IF thrudef # NIL THEN thru := TRUE; begin := TRUE END
END Copy;

(* sh: a command gathered and run; "# shell cmd..." in the graph *)
PROCEDURE ShellInit*;
BEGIN
  GrapOut.String("# shell cmd..."); GrapOut.Ln;
  Clear(shellbuf)
END ShellInit;

(* s added to the command as written (chunk 1's #2b: the C made each
   ' '\'', which the C it came from wrapped in '...', and which here,
   with no wrapper, broke a command with a quote in it) *)
PROCEDURE ShellText*(s-: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Add(shellbuf, s[i]); INC(i) END
END ShellText;

(* The command run, after grap's output so far is written, as the
   user's #6a of 2026-12-14 has it: the C's output, a pipe's or a
   file's, waited in its buffer, and came after the command's *)
PROCEDURE ShellExec*;
VAR cmd: UnixProcesses.Command; pr: UnixProcesses.Process;
  err: UnixErrors.Error;
BEGIN
  IF sflag THEN Warning("-S inhibited execution of shell command")
  ELSE
    RoffOut.Flush;
    cmd := UnixProcesses.NewCommand(Shell);
    UnixProcesses.Add(cmd, "-c"); UnixProcesses.Add(cmd, shellbuf.s^);
    IF UnixProcesses.Start(cmd, pr, err) & UnixProcesses.Wait(pr, err) THEN END
  END
END ShellExec;

(* The file read by getdata and by the File source, pushed as main
   pushes each *)
PROCEDURE SetInput*(r: RoffInput.Reader; name: Str);
BEGIN
  cur := 0;
  files[0].reader := r; files[0].name := name; files[0].lineno := 0;
  PushSrc(File, name); inputSrc := srcp
END SetInput;

(* After a syntax error, the graph given up, as pic's is (the user's
   #2b of 2026-12-14): every source above the input file's dropped
   (macros, their arguments, strings, what was given back, a thru,
   copy's files), so getdata can skip the input file's lines to the
   ".G2". The C went on reading the rest of the graph as text after
   it. *)
PROCEDURE Abandon*;
BEGIN
  WHILE cur > 0 DO
    RoffInput.Close(files[cur].reader); files[cur].reader := NIL;
    DEC(cur)
  END;
  srcp := inputSrc;
  pb := -1; argfp := 0; begin := FALSE;
  thru := FALSE; thrudef := NIL; untilstr := NIL
END Abandon;

BEGIN
  NEW(files, 4); cur := 0;
  synerr := FALSE; errno := 0; sflag := FALSE;
  thru := FALSE; thrudef := NIL; untilstr := NIL; NewGraph;
  srcp := 0; src[0].type := None; inputSrc := 0;
  pb := -1; ep := 0; begin := FALSE; argfp := 0; ringOff := FALSE;
  newfile := NIL; exiting := FALSE;
  empty := RoffStrings.New("");
  g2String := RoffStrings.Concat3(0AX, ".G2", 0AX)
END GrapInput.
