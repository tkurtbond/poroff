MODULE PicInput;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicInput: pic's input, a stack of sources (the files, the strings
   and definitions pushed back, the characters given back), with
   define, copy, thru and sh, and its messages.

   Ported from heirloom-doctools' pic/input.c (all of it), the messages
   of pic/misc.c (FATAL, WARNING), pic/symtab.c's getvar and getfval,
   and pic/pltroff.c's printlf, at 2e9b0c6, under their licence, the
   Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)input.c	1.8 (gritter) 12/25/06

   What the C does, which this keeps:
   - The sources are a stack of 50: a String is read to its end, and
     popped as soon as its last character is read; a Macro (a
     definition being expanded) puts $1 to $20 as Strings of its
     frame's arguments, and pops its frame at its end; a Char is the
     top of the pushback buffer (2000 characters), whichever it is; a
     Thru gives the newline that ends a line copied through a macro,
     and has the next line read; a Free is the then or else part of
     an if, done with. Below them all is the file, which at its end
     ends pic ("end of file inside .PS/.PE") if it is the input, and
     is popped if copy opened it.
   - A NUL read is given as it is, and the lexer takes it for the end
     (PicLex).
   - Every character read by Input is kept in a ring of 200, and a
     character given back (Unput) is taken off it, so a message can
     show the context: the line read so far up to its last word,
     ">>>", the last word, "<<<", the characters given back, and the
     rest of the line from the file (which is read so, and not counted
     as a line read). A message then pushes back "\n.PE\n", for
     safety.
   - An error is printed only if none was before it in the picture
     (synerr), and stops the picture's output (PicMain): pic gives one
     error a picture.
   - A thru line is split into arguments at blanks and commas, a
     quoted one kept whole with its quotes, a backslash in it keeping
     the character after it; ".PE" or the until string as the first
     ends the thru.
   - errno: a message is followed, after its text, by perror's "???:
     " and the system's message when a file didn't open.
   - -d (dbg) traces, on standard output, the definitions and the
     arguments, and at 2 and above every source pushed and popped and
     every character read.

   What it fixes (decision 11):
   - The C's error, when its stack of sources or its pushback is full,
     pushes "\n.PE\n" (eprint) onto the full stack, which errs again,
     over and over, writing past the stack until pic crashes; and the
     pushback's error printed a character past its end. Here the
     message is printed once, and pic exits.
   - The context's line, when no newline is in the ring before it,
     began a byte before the ring (a NUL, printed); here it begins at
     the ring's start. When the file has nothing left (or never
     opened, when the C crashed), the C prints the ring as an earlier
     line left it, to its first NUL or past its end; here nothing.
     A run of newlines at the ring's end is skipped up to
     its end at most.
   - Arguments past the twentieth (a definition's or a thru line's)
     were written past their table; here they are read and dropped.
     An argument longer than the 1000 bytes the C gave all of a
     frame's arguments goes on; here each argument is a string of its
     own.
   - A file copied thru a macro that ends inside a line ended the thru
     (thrudef NULL) and then expanded that line through NULL, which
     crashed; here the line is expanded through the macro it began
     with, as if the file ended with a newline.
   - copy's files have no fixed bound (the C's 10 were not checked),
     and neither has a shell command (its 1000 bytes were).
   - -d's trace of a file pushed took its name for its record, and
     printed what that pointed to, or crashed; here it prints the
     name.

   What it changes, by the user's choices of 2026-12-13 (PLAN.md,
   Phase 11.1, chunk 1):
   - #1b: the definition of "pid" is kept out of the ring, so a
     message's context doesn't show it.
   - #5b: perror's line follows only a file that didn't open; the C's
     followed any message given while errno was set, by a number too
     big, say, long before.
   - #7b: a WARNING is "pic: warning: s near file:line", with no
     context, and the picture goes on, as GNU pic's warnings do; the C
     gave it as an error, which gave the picture up. The errors (a
     syntax error, a variable or place not there, and FATAL's) are
     still the C's. *)

IMPORT UnixErrors, UnixProcesses, RoffStrings, RoffInput, RoffOut, RoffDiag,
  PicSym, PicTables;

CONST
  (* the sources' types *)
  None = 0; String* = 1; Macro* = 2; File* = 4; Char* = 8; Thru* = 16;
  Free* = 32;

  MaxSrc = 50;
  PbSize = 2000;
  EbSize = 200;
  MaxArgs* = 20;
  MaxFrames = 10;
  ErrMax = 4095;  (* the C's errbuf, less its NUL *)
  Nl = 0AX; Tab = 09X;
  Shell = "sh";
  AtBol = 0; Dot = 1; DotP = 2; InLine = 3;  (* peState's *)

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
  synerr*: BOOLEAN;  (* a message given in this picture *)
  errno*: INTEGER;  (* the C's errno, for perror's line in a message *)
  sflag*: BOOLEAN;  (* -S: sh's commands not run *)
  thru*: BOOLEAN;  (* copying through a macro *)
  thrudef*: PicSym.Symbol;  (* the macro being copied through *)
  untilstr*: Str;  (* the line that ends a thru *)
  dbg*: INTEGER;  (* -d's level: 1 the definitions and arguments, 2
    every source pushed and popped and every character read too *)
  atBol*: BOOLEAN;  (* the input file's last character read in the
    picture ended a line, or none has been read *)
  filePE*: BOOLEAN;  (* the input file's ".PE" line has been read in
    the picture: a picture given up skips no lines then *)

  src: ARRAY MaxSrc OF Source;
  srcp: INTEGER;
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
  peState: INTEGER;  (* how much of a ".PE" begins the input file's
    line: AtBol, Dot (".", blanks), DotP (".P"), or InLine *)
  empty, peString: Str;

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

(* printlf: ".lf n f", or ".lf n" with no f *)
PROCEDURE PrintLf*(n: INTEGER; f: Str);
BEGIN
  RoffOut.String(".lf "); RoffOut.Int(n);
  IF f # NIL THEN RoffOut.Char(" "); RoffOut.String(f^) END;
  RoffOut.Ln
END PrintLf;

PROCEDURE ^PushSrc*(type: INTEGER; s: Str);

(* c, read from the input file in a picture: atBol, and whether it
   makes a ".PE" line, as the lexer's rule reads one, kept *)
PROCEDURE Track(c: CHAR);
BEGIN
  IF c = Nl THEN peState := AtBol
  ELSE
    CASE peState OF
    | AtBol: IF c = "." THEN peState := Dot ELSE peState := InLine END
    | Dot:
      IF c = "P" THEN peState := DotP
      ELSIF (c # " ") & (c # Tab) THEN peState := InLine
      END
    | DotP:
      IF c = "E" THEN filePE := TRUE END;
      peState := InLine
    | InLine:
    END
  END;
  atBol := peState = AtBol
END Track;

(* A picture begun: its first line is next *)
PROCEDURE NewPicture*;
BEGIN
  peState := AtBol; atBol := TRUE; filePE := FALSE
END NewPicture;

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
  WHILE p < q DO RoffDiag.Char(ebuf[p]); INC(p) END;
  RoffDiag.String(" >>> ");
  WHILE p < ep DO RoffDiag.Char(ebuf[p]); INC(p) END;
  RoffDiag.String(" <<< ");
  WHILE pb >= 0 DO RoffDiag.Char(pbuf[pb]); DEC(pb) END;
  (* fgets: the rest of the line, 199 bytes at most; none at the
     file's end, or from a file that didn't open (the C printed what
     an earlier line left, or read through its NULL, and crashed).
     Not past the input file's ".PE": the C read the line after the
     picture, which was lost; and a line read is counted, where the C
     left the line numbers one short (the user's #1b of 2026-12-13) *)
  r := files[cur].reader;
  IF (cur = 0) & filePE THEN r := NIL END;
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
  IF ~exiting THEN PushSrc(String, peString) END;
  ep := 0
END Context;

(* s, to the C's 4095 bytes, into the message begun *)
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

(* yyerror: s, where in the file, and the context, unless a message
   was given in this picture already; the picture is given up *)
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

(* WARNING: "pic: warning: s near file:line", and the picture goes on
   (the user's #7b of 2026-12-13: the C gave a warning as an error,
   which gave the picture up); none after an error in the picture,
   which is given up already *)
PROCEDURE Warning*(s-: ARRAY OF CHAR);
BEGIN
  IF synerr THEN RETURN END;
  RoffOut.Flush;
  RoffDiag.Begin;
  RoffDiag.String("warning: ");
  Text4095(s);
  Near;
  RoffDiag.End
END Warning;

(* FATAL and WARNING of a message in two pieces *)
PROCEDURE Fatal2(a-, b-: ARRAY OF CHAR);
VAR s: Str;
BEGIN
  s := RoffStrings.Concat(a, b); Fatal(s^)
END Fatal2;

PROCEDURE Warning2(a-, b-: ARRAY OF CHAR);
VAR s: Str;
BEGIN
  s := RoffStrings.Concat(a, b); Warning(s^)
END Warning2;

PROCEDURE Error2(a-, b-: ARRAY OF CHAR);
VAR s: Str;
BEGIN
  s := RoffStrings.Concat(a, b); Error(s^)
END Error2;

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
  IF dbg > 1 THEN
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
  IF dbg > 1 THEN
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

(* unput: c given back, read next *)
PROCEDURE Unput*(c: CHAR);
BEGIN
  IF pb + 1 >= PbSize THEN Fatal("pushback overflow") END;
  INC(pb);
  DEC(ep);
  IF ep < 0 THEN ep := EbSize - 1 END;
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
        IF cur = 0 THEN Track(c) END;
        RETURN c
      END;
      IF cur = 0 THEN Fatal("end of file inside .PS/.PE") END;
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
  IF dbg > 1 THEN Trace(" <"); RoffOut.Char(c); Trace(">") END;
  IF ep >= EbSize THEN ep := 0 END;
  ebuf[ep] := c; INC(ep);
  RETURN c
END Input;

(* do_thru: one line read, split into arguments, and the macro copied
   through pushed with them *)
(* -d's "arg f.n = <a>" for each of frame ap's arguments *)
PROCEDURE TraceArgs(ap, argcnt: INTEGER);
VAR i: INTEGER;
BEGIN
  IF dbg > 0 THEN
    FOR i := 0 TO argcnt - 1 DO
      IF i < MaxArgs THEN
        Trace("arg "); RoffOut.Int(ap); RoffOut.Char(".");
        RoffOut.Int(i + 1); Trace(" = "); Angled(args[ap].argstk[i])
      END
    END
  END
END TraceArgs;

PROCEDURE DoThru;
VAR c: CHAR; ap, argcnt, i: INTEGER; b: Buffer; def: PicSym.Symbol;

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
      IF argcnt < MaxArgs THEN args[ap].argstk[argcnt] := Text(b) END;
      INC(argcnt)
    END
  END;
  IF argcnt = 0 THEN PushSrc(Thru, NIL); RETURN END;  (* a blank line *)
  FOR i := argcnt TO MaxArgs - 1 DO args[ap].argstk[i] := empty END;
  TraceArgs(ap, argcnt);
  IF RoffStrings.Equal(args[ap].argstk[0]^, ".PE") THEN
    thru := FALSE; thrudef := NIL;
    PushSrc(String, peString);
    RETURN
  END;
  IF (untilstr # NIL) & RoffStrings.Equal(args[ap].argstk[0]^, untilstr^) THEN
    thru := FALSE; thrudef := NIL; untilstr := NIL;
    RETURN
  END;
  PushSrc(Thru, NIL);
  IF dbg > 0 THEN Trace("do_thru pushing back "); Angled(def.val.p) END;
  argfp := ap;
  PushSrc(Macro, def.val.p)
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
  IF dbg > 0 THEN
    Trace("delimstr "); Trace(what); RoffOut.Char(" "); RoffOut.Char(delim);
    Trace(" <"); RoffOut.String(b.s^); Trace("> "); RoffOut.Char(delim);
    RoffOut.Ln
  END;
  RETURN Text(b)
END DelimStr;

(* definition: s defined as the delimited text that follows *)
(* -d's "installing s as `p'" *)
PROCEDURE TraceInstall(s-: ARRAY OF CHAR; p: Str);
BEGIN
  IF dbg > 0 THEN
    Trace("installing "); Trace(s); Trace(" as `"); RoffOut.String(p^);
    Trace("'"); RoffOut.Ln
  END
END TraceInstall;

PROCEDURE Definition*(s-: ARRAY OF CHAR);
VAR p: Str; stp: PicSym.Symbol; v: PicSym.Value;
BEGIN
  p := DelimStr("definition");
  stp := PicSym.Lookup(s);
  IF stp # NIL THEN
    IF stp.type # PicTables.DEFNAME THEN
      Warning2(s, " used as variable and definition");
      RETURN
    END;
    stp.val.p := p
  ELSE
    v.p := p;
    stp := PicSym.MakeVar(RoffStrings.New(s), PicTables.DEFNAME, v)
  END;
  TraceInstall(s, p)
END Definition;

(* undefine: s is "undef name" or "undefine name" *)
PROCEDURE Undefine*(s-: ARRAY OF CHAR);
VAR i: INTEGER; name: Str;
BEGIN
  i := 0;
  WHILE (s[i] # " ") & (s[i] # Tab) DO INC(i) END;
  WHILE (s[i] = " ") OR (s[i] = Tab) DO INC(i) END;
  name := RoffStrings.Sub(s, i, RoffStrings.Length(s) - i);
  PicSym.FreeDef(name^)
END Undefine;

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
PROCEDURE DoDef*(stp: PicSym.Symbol);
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
  PushSrc(Macro, stp.val.p)
END DoDef;

(* copyfile, copydef, copyuntil: what copy is to do *)
PROCEDURE CopyFile*(s: Str);
BEGIN
  newfile := s
END CopyFile;

PROCEDURE CopyDef*(p: PicSym.Symbol);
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
PROCEDURE CopyThru*(s-: ARRAY OF CHAR): PicSym.Symbol;
VAR p: PicSym.Symbol; q: Str; v: PicSym.Value;
BEGIN
  p := PicSym.Lookup(s);
  IF p # NIL THEN
    IF p.type = PicTables.DEFNAME THEN
      p.val.p := AddNewline(p.val.p);
      RETURN p
    END;
    Fatal2(s, " used as define and name")
  END;
  PbStr(RoffStrings.New(s));  (* its first character is the delimiter *)
  q := DelimStr("thru body");
  p := PicSym.Lookup("nameless");
  IF p # NIL THEN p.val.p := q
  ELSE
    v.p := q;
    p := PicSym.MakeVar(RoffStrings.New("nameless"), PicTables.DEFNAME, v)
  END;
  p.val.p := AddNewline(p.val.p);
  TraceInstall("nameless", p.val.p);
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

(* sh: a command gathered and run *)
PROCEDURE ShellInit*;
BEGIN
  Clear(shellbuf)
END ShellInit;

PROCEDURE ShellText*(s-: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Add(shellbuf, s[i]); INC(i) END
END ShellText;

PROCEDURE ShellExec*;
VAR cmd: UnixProcesses.Command; pr: UnixProcesses.Process;
  err: UnixErrors.Error;
BEGIN
  IF sflag THEN Warning("-S inhibited execution of shell command")
  ELSE
    RoffOut.Flush;  (* the C's stdout is a pipe's or a file's buffer *)
    cmd := UnixProcesses.NewCommand(Shell);
    UnixProcesses.Add(cmd, "-c"); UnixProcesses.Add(cmd, shellbuf.s^);
    IF UnixProcesses.Start(cmd, pr, err) & UnixProcesses.Wait(pr, err) THEN END
  END
END ShellExec;

(* getvar: s's value, or a warning and a value of zeros *)
PROCEDURE GetVar*(s-: ARRAY OF CHAR; VAR v: PicSym.Value);
VAR p: PicSym.Symbol;
BEGIN
  p := PicSym.Lookup(s);
  IF p = NIL THEN
    IF (s[0] >= "a") & (s[0] <= "z") THEN
      Error2("no such variable as ", s)
    ELSE
      Error2("no such place as ", s)
    END;
    v.i := 0; v.p := NIL; v.o := NIL; v.f := 0; v.st := NIL
  ELSE
    v := p.val
  END
END GetVar;

PROCEDURE GetFval*(s-: ARRAY OF CHAR): LONGREAL;
VAR v: PicSym.Value;
BEGIN
  GetVar(s, v);
  RETURN v.f
END GetFval;

(* main's start: "pid" defined as pid, and the input's file pushed *)
PROCEDURE Start*(pid: INTEGER);
VAR n: ARRAY 24 OF CHAR; i, j: INTEGER; c: CHAR;
BEGIN
  i := 0;
  REPEAT n[i] := CHR(ORD("0") + pid MOD 10); pid := pid DIV 10; INC(i)
  UNTIL pid = 0;
  FOR j := 0 TO i DIV 2 - 1 DO
    c := n[j]; n[j] := n[i - 1 - j]; n[i - 1 - j] := c
  END;
  n[i] := 0X;
  PushSrc(String, RoffStrings.Concat3("/", n, "/"));
  Definition("pid");
  (* "/pid/" kept out of the ring, so no message's context shows it
     (the user's #1b of 2026-12-13) *)
  FOR i := 0 TO EbSize - 1 DO ebuf[i] := 0X END;
  ep := 0;
  cur := 0;
  PushSrc(File, NIL)
END Start;

(* After a syntax error, the picture given up, as gpic gives it up
   (the user's #1b of 2026-12-13): every source above the input file's
   dropped (macros, their arguments, strings, what was given back, a
   thru, copy's files), so getdata can skip the input file's lines to
   the ".PE". The C went on reading the rest of the picture as text
   after the picture, and left what was pending for the next one. *)
PROCEDURE Abandon*;
VAR k: INTEGER;
BEGIN
  WHILE cur > 0 DO
    RoffInput.Close(files[cur].reader); files[cur].reader := NIL;
    DEC(cur)
  END;
  k := 1;
  WHILE (k < srcp) & (src[k].type # File) DO INC(k) END;
  IF src[k].type = File THEN srcp := k END;
  pb := -1; argfp := 0; begin := FALSE;
  thru := FALSE; thrudef := NIL; untilstr := NIL
END Abandon;

(* The input's file, read by getdata and by the File source *)
PROCEDURE SetInput*(r: RoffInput.Reader; name: Str);
BEGIN
  files[0].reader := r; files[0].name := name; files[0].lineno := 0
END SetInput;

BEGIN
  NEW(files, 4); cur := 0;
  synerr := FALSE; errno := 0; sflag := FALSE; dbg := 0;
  thru := FALSE; thrudef := NIL; untilstr := NIL; NewPicture;
  srcp := 0; src[0].type := None;
  pb := -1; ep := 0; begin := FALSE; argfp := 0;
  newfile := NIL; exiting := FALSE;
  empty := RoffStrings.New("");
  peString := RoffStrings.Concat3(0AX, ".PE", 0AX)
END PicInput.
