MODULE RoffInput;
(* RoffInput: reading the tools' input files a byte at a time, as the
   C's getc does, and a line at a time, as their fgets loops do.

   It gives bytes, not characters: each tool decodes UTF-8 its own way
   (troff gathers bytes until mbrtowc decides, n1.c; tbl and eqn mostly
   pass bytes through), so the decoding is the tool's. A file is opened
   by the name as given, relative to the working directory, as every C
   tool opens it; none searches a path for its input or for .so.

   A read error ends the file, as getc's EOF does. Most of the C tools
   never call ferror; tbl does, and reports strerror's message, so the
   Reader keeps it (failed, error).

   The Readers open are kept in a list, and RoffDiag.Exit closes them
   (CloseAll, its hook), so that no tool ends with its input open,
   whatever path it ends by: the C tools leave that to the system, but
   then valgrind's --track-fds (make valgrind) couldn't tell a file
   left open at the end from one leaked on the way (PLAN.md, Phase 7.8,
   chunk 3).

   Halts (AGENTS.md, "Halt codes"): 103, a read from a Reader that is
   closed.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT UnixFiles, UnixErrors, RoffStrings, RoffDiag;

CONST
  BufSize = 8192;
  StdIn = 0;
  Closed = 103;

TYPE
  Reader* = POINTER TO ReaderDesc;
  ReaderDesc* = RECORD
    name-: RoffStrings.String;  (* as the tool names it in messages *)
    eof-: BOOLEAN;  (* the end was met: Read has nothing more *)
    line-: LONGINT;  (* the newlines read so far *)
    failed-: BOOLEAN;  (* the end was a read error, not the file's end *)
    error-: ARRAY UnixErrors.TextLen OF CHAR;  (* then strerror's text *)
    fd: LONGINT;
    open: BOOLEAN;
    buf: ARRAY BufSize OF CHAR;
    pos, len: LONGINT;
    next: Reader  (* in the list of those open *)
  END;

VAR
  opened: Reader;  (* the Readers open, the last opened first *)

PROCEDURE Init(r: Reader; name-: ARRAY OF CHAR; fd: LONGINT);
BEGIN
  r.name := RoffStrings.New(name);
  r.eof := FALSE; r.line := 0; r.fd := fd; r.open := TRUE;
  r.failed := FALSE; r.error := "";
  r.pos := 0; r.len := 0;
  r.next := opened; opened := r
END Init;

(* Opens the file path as r, or gives FALSE, r NIL, and err, whose text
   is perror's: "<path>: <the system's message>". *)
PROCEDURE Open*(path-: ARRAY OF CHAR; VAR r: Reader;
    VAR err: UnixErrors.Error): BOOLEAN;
  VAR fd: LONGINT; p: RoffStrings.String;
BEGIN
  r := NIL;
  p := RoffStrings.New(path);
  IF ~UnixFiles.OpenRead(p^, {}, fd, err) THEN
    UnixErrors.SetSystem(err, err.code, p^);
    RETURN FALSE
  END;
  NEW(r); Init(r, p^, fd);
  RETURN TRUE
END Open;

(* Standard input as a Reader, called name in messages: troff calls it
   "<standard input>", tbl "-" *)
PROCEDURE OpenStdin*(name-: ARRAY OF CHAR): Reader;
  VAR r: Reader;
BEGIN
  NEW(r); Init(r, name, StdIn);
  RETURN r
END OpenStdin;

(* The open descriptor fd as a Reader, called name in messages; Close
   closes fd. troff's .pso reads its command's output from a pipe so. *)
PROCEDURE OpenFd*(fd: LONGINT; name-: ARRAY OF CHAR): Reader;
  VAR r: Reader;
BEGIN
  NEW(r); Init(r, name, fd);
  RETURN r
END OpenFd;

(* Refills r's buffer; FALSE at the end, or on an error *)
PROCEDURE Fill(r: Reader): BOOLEAN;
  VAR n, i: LONGINT; err, msg: UnixErrors.Error;
BEGIN
  r.pos := 0; r.len := 0;
  IF ~r.eof THEN
    IF ~UnixFiles.Read(r.fd, r.buf, 0, BufSize, n, err) THEN
      r.eof := TRUE; r.failed := TRUE;
      (* the text is "<what>: <message>": an empty what leaves ": " *)
      UnixErrors.SetSystem(msg, err.code, "");
      i := 2;
      WHILE msg.text[i] # 0X DO r.error[i - 2] := msg.text[i]; INC(i) END;
      r.error[i - 2] := 0X
    ELSIF n > 0 THEN
      r.len := n
    ELSE
      r.eof := TRUE
    END
  END;
  RETURN r.len > 0
END Fill;

(* The next byte of r in ch, or FALSE, ch 0X, at the end *)
PROCEDURE Read*(r: Reader; VAR ch: CHAR): BOOLEAN;
BEGIN
  ASSERT(r.open, Closed);
  IF (r.pos = r.len) & ~Fill(r) THEN ch := 0X; RETURN FALSE END;
  ch := r.buf[r.pos]; INC(r.pos);
  IF ch = 0AX THEN INC(r.line) END;
  RETURN TRUE
END Read;

(* The next line of r in line[0 .. len-1], its newline included if it
   has one, with a 0X after it; line is made larger as it needs to be.
   FALSE, len 0, at the end. A line may hold 0Xs: len counts them. *)
PROCEDURE ReadLine*(r: Reader; VAR line: RoffStrings.String;
    VAR len: LONGINT): BOOLEAN;
  VAR ch: CHAR; b: RoffStrings.String; i: LONGINT;
BEGIN
  IF line = NIL THEN NEW(line, 128) END;
  len := 0;
  LOOP
    IF ~Read(r, ch) THEN EXIT END;
    IF len + 1 >= LEN(line^) THEN
      NEW(b, 2 * LEN(line^));
      FOR i := 0 TO len - 1 DO b[i] := line[i] END;
      line := b
    END;
    line[len] := ch; INC(len);
    IF ch = 0AX THEN EXIT END
  END;
  line[len] := 0X;
  RETURN len > 0
END ReadLine;

(* Whether r is a directory. Some systems read a directory's bytes
   (NetBSD), others fail (Linux, EISDIR); a caller that must treat a
   directory the same everywhere asks this first. Halts (103) for a
   Reader that is closed. *)
PROCEDURE IsDirectory*(r: Reader): BOOLEAN;
  VAR kind: INTEGER; err: UnixErrors.Error;
BEGIN
  ASSERT(r.open, Closed);
  RETURN UnixFiles.KindOf(r.fd, kind, err) & (kind = UnixFiles.directory)
END IsDirectory;

(* Lets r be read again after its end, as clearerr lets stdio: a
   terminal gives more after a ctrl-D (addbib). A read error stays the
   end. Halts (103) for a Reader that is closed. *)
PROCEDURE ClearEof*(r: Reader);
BEGIN
  ASSERT(r.open, Closed);
  IF ~r.failed THEN r.eof := FALSE END
END ClearEof;

(* Closes r; standard input stays open, as the C tools leave it *)
PROCEDURE Close*(r: Reader);
  VAR p: Reader;
BEGIN
  ASSERT(r.open, Closed);
  IF r.fd # StdIn THEN UnixFiles.Close(r.fd) END;
  r.open := FALSE;
  IF opened = r THEN
    opened := r.next
  ELSE
    p := opened;
    WHILE p.next # r DO p := p.next END;
    p.next := r.next
  END;
  r.next := NIL
END Close;

(* Closes every Reader still open; RoffDiag.Exit's hook *)
PROCEDURE CloseAll;
BEGIN
  WHILE opened # NIL DO Close(opened) END
END CloseAll;

BEGIN
  opened := NIL;
  RoffDiag.closeInputs := CloseAll
END RoffInput.
