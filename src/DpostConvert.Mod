MODULE DpostConvert;
(* DpostConvert: x X PI's PDF and SVG pictures made EPS for dpost, so
   that dpost puts them on the page as it puts any EPS (PLAN.md, Phase
   16.4, chunk 6, part 4, chunk 6's #3b). The reference copies them in
   as they are, which breaks the page.

   A PDF picture's page is made EPS by poppler's pdftops -eps, or the
   program PDFTOPS names (the user's #1a, #4a), given the PDF on its
   standard input; the page is first looked for through PdfRead, so a
   page the picture hasn't gets dpdf's message. An SVG picture is made
   PDF by rsvg-convert, or RSVG_CONVERT's program, as dpdf makes it
   (DpdfPicture: a file's by its name, an in-line one on standard
   input), and that PDF made EPS by pdftops (#2a), so that both kinds
   go one way and the EPS has no date in it.

   A picture made EPS is kept, for the same picture again: by its page
   and bytes, and an SVG file's by its name too, as DpdfPicture keeps
   its forms.

   Failed and Flatten serve dpdf's pictures too, so that a program's
   failure is told the same way in both.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, Out := DpostOut, Pic := DpostPicture, PdfRead,
  RoffArgs, RoffPipe, UnixProcesses;

TYPE
  (* a picture made EPS: its name, page and bytes, data[0 .. n-1], and
     the EPS, eps[0 .. neps-1] *)
  Made = POINTER TO MadeDesc;
  MadeDesc = RECORD
    name, data, eps: S.String;
    n, neps: LONGINT;
    page: INTEGER;
    file: BOOLEAN;
    next: Made
  END;

VAR made: Made;

(* s's bytes as a string, with a 0X after them *)
PROCEDURE Flatten*(s: Out.Stream; VAR t: S.String; VAR n: LONGINT);
  VAR c: Out.Cursor; d: Out.Data; k, i: LONGINT;
BEGIN
  NEW(t, SHORT(Out.Length(s)) + 1); n := 0;
  Out.Open(s, c);
  WHILE Out.Next(c, d, k) DO
    FOR i := 0 TO k - 1 DO t[n + i] := d[i] END;
    INC(n, k)
  END;
  t[n] := 0X
END Flatten;

(* why, what o holds *)
PROCEDURE Why(o: Out.Stream; VAR why: ARRAY OF CHAR);
  VAR t: S.String; n: LONGINT;
BEGIN
  Flatten(o, t, n); COPY(t^, why)
END Why;

(* What program prog's ending says, or the first line of its message,
   when it made a picture into (PDF or EPS) and failed *)
PROCEDURE Failed*(prog-, into-: ARRAY OF CHAR; VAR r: RoffPipe.Result;
    VAR why: ARRAY OF CHAR);
  VAR i: LONGINT; o: Out.Stream;
BEGIN
  o := Out.New();
  IF ~r.exited THEN
    Out.String(o, "can't be made "); Out.String(o, into); Out.String(o, ": ");
    Out.String(o, prog); Out.String(o, " was ended by a signal")
  ELSIF r.status = 127 THEN
    Out.String(o, "can't be made "); Out.String(o, into); Out.String(o, ": ");
    Out.String(o, prog); Out.String(o, " can't be run")
  ELSE
    Out.String(o, "makes "); Out.String(o, prog); Out.String(o, " fail");
    i := 0;
    WHILE (i < r.nerr) & (r.err[i] # 0AX) DO INC(i) END;
    IF i > 0 THEN Out.String(o, ": "); Out.Slice(o, r.err^, 0, i) END
  END;
  Why(o, why)
END Failed;

(* The program the environment variable var names, or else dflt *)
PROCEDURE Program*(var-, dflt-: ARRAY OF CHAR): S.String;
  VAR p: S.String;
BEGIN
  p := RoffArgs.Getenv(var);
  IF (p = NIL) OR (p[0] = 0X) THEN p := S.New(dflt) END;
  RETURN p
END Program;

(* why, that the picture has no page page, having has *)
PROCEDURE NoPage*(page: INTEGER; has: LONGINT; VAR why: ARRAY OF CHAR);
  VAR o: Out.Stream;
BEGIN
  o := Out.New(); Out.String(o, "has no page "); Out.Int(o, page);
  Out.String(o, " (it has "); Out.Int(o, has); Out.String(o, ")");
  Why(o, why)
END NoPage;

(* Runs cmd with data[0 .. n-1] on its standard input, into: its
   output in r, or FALSE, with why *)
PROCEDURE Run(cmd: UnixProcesses.Command; prog-, into-: ARRAY OF CHAR;
    data: S.String; n: LONGINT; VAR r: RoffPipe.Result; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR o: Out.Stream;
BEGIN
  IF ~RoffPipe.Run(cmd, data, n, r, why) THEN
    o := Out.New(); Out.String(o, "can't be made "); Out.String(o, into);
    Out.String(o, ": "); Out.String(o, why); Why(o, why);
    RETURN FALSE
  END;
  IF ~r.exited OR (r.status # 0) THEN Failed(prog, into, r, why); RETURN FALSE END;
  RETURN TRUE
END Run;

(* The PDF data[0 .. n-1]'s page made EPS by pdftops *)
PROCEDURE ToEps(data: S.String; n: LONGINT; page: INTEGER; VAR eps: S.String;
    VAR neps: LONGINT; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR prog: S.String; cmd: UnixProcesses.Command; r: RoffPipe.Result;
    o: Out.Stream; t: S.String; k: LONGINT;
BEGIN
  prog := Program("PDFTOPS", "pdftops");
  cmd := UnixProcesses.NewCommand(prog^);
  UnixProcesses.Add(cmd, "-eps");
  o := Out.New(); Out.Int(o, page); Flatten(o, t, k);
  UnixProcesses.Add(cmd, "-f"); UnixProcesses.Add(cmd, t^);
  UnixProcesses.Add(cmd, "-l"); UnixProcesses.Add(cmd, t^);
  UnixProcesses.Add(cmd, "-"); UnixProcesses.Add(cmd, "-");
  IF ~Run(cmd, prog^, "EPS", data, n, r, why) THEN RETURN FALSE END;
  eps := r.out; neps := r.nout;
  RETURN TRUE
END ToEps;

(* The SVG picture sp made PDF by rsvg-convert, in pdf[0 .. n-1] *)
PROCEDURE SvgPdf(VAR sp: Pic.Spec; VAR pdf: S.String; VAR n: LONGINT;
    VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR prog, t: S.String; cmd: UnixProcesses.Command; r: RoffPipe.Result; k: LONGINT;
BEGIN
  prog := Program("RSVG_CONVERT", "rsvg-convert");
  cmd := UnixProcesses.NewCommand(prog^);
  UnixProcesses.Add(cmd, "-f"); UnixProcesses.Add(cmd, "pdf");
  IF sp.file THEN
    (* "--", so that a name begun with "-" is a file's *)
    UnixProcesses.Add(cmd, "--"); UnixProcesses.Add(cmd, sp.name^);
    t := S.New(""); k := 0
  ELSE t := sp.data; k := sp.n
  END;
  IF ~Run(cmd, prog^, "EPS", t, k, r, why) THEN RETURN FALSE END;
  pdf := r.out; n := r.nout;
  RETURN TRUE
END SvgPdf;

(* Whether a and b[0 .. m-1] are the same n bytes *)
PROCEDURE Same*(a: S.String; n: LONGINT; b: S.String; m: LONGINT): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF n # m THEN RETURN FALSE END;
  IF a = b THEN RETURN TRUE END;
  i := 0;
  WHILE (i < n) & (a[i] = b[i]) DO INC(i) END;
  RETURN i = n
END Same;

(* sp's picture, a PDF or SVG one (kind), made EPS: sp's data the EPS
   and its page 1; FALSE, with why, if it can't be *)
PROCEDURE Make*(VAR sp: Pic.Spec; kind: INTEGER; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR m: Made; d: PdfRead.Doc; eps, pdf: S.String; neps, n: LONGINT; ok: BOOLEAN;
BEGIN
  m := made;
  WHILE (m # NIL) & ~((m.page = sp.page) & Same(m.data, m.n, sp.data, sp.n)
      & ((kind # Pic.KindSVG) OR (m.file = sp.file)
        & (~sp.file OR S.Equal(m.name^, sp.name^)))) DO
    m := m.next
  END;
  IF m = NIL THEN
    IF kind = Pic.KindPDF THEN
      ok := PdfRead.Open(sp.data, sp.n, d, why);
      IF ok & ((sp.page < 1) OR (sp.page > PdfRead.PageCount(d))) THEN
        NoPage(sp.page, PdfRead.PageCount(d), why); ok := FALSE
      END;
      ok := ok & ToEps(sp.data, sp.n, sp.page, eps, neps, why)
    ELSE
      IF sp.page # 1 THEN NoPage(sp.page, 1, why); ok := FALSE
      ELSE ok := SvgPdf(sp, pdf, n, why) & ToEps(pdf, n, 1, eps, neps, why)
      END
    END;
    IF ~ok THEN RETURN FALSE END;
    NEW(m); m.name := sp.name; m.data := sp.data; m.n := sp.n;
    m.page := sp.page; m.file := sp.file; m.eps := eps; m.neps := neps;
    m.next := made; made := m
  END;
  sp.data := m.eps; sp.n := m.neps; sp.page := 1;
  RETURN TRUE
END Make;

END DpostConvert.
