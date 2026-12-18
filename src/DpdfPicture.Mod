MODULE DpdfPicture;
(* DpdfPicture: x X PI's pictures made form XObjects for dpdf (PLAN.md,
   Phase 16.4, chunk 6). A PDF picture's page is copied into the PDF
   through PdfRead (the user's #1a); a PostScript or EPS picture is made
   PDF by gs and that copied in turn (#6a), as polout's LoutPDFForm
   does, the picture as dpost would put it in (DpostPicture's Copy).

   gs reads the picture on its standard input and writes the PDF on its
   standard output (RoffPipe), so no file is made. It doesn't run the
   picture as a file, so its -dEPSCrop is done here: the page is the
   bounding box's size, the picture moved to it, as -dEPSCrop does; and
   since gs stops reading at an error, which would get dpdf SIGPIPE,
   the picture runs inside stopped, the rest of it read and passed
   over, its error then told on gs's standard error and raised again,
   so that gs fails. showpage and its kin do nothing, as in dpost's
   ps_include.ps, and quit too; the page is shown once, at the end.
   A JPEG or PNG picture is made an image by DpdfImage.

   An SVG picture (XML whose first element is svg, or gzipped, as an
   .svgz is) is made PDF by rsvg-convert, or the program RSVG_CONVERT
   names, and its page copied in (the user's #2a, #1b, #4b, part 3). A
   picture from a file is given by its name, so that the images and
   stylesheets it names by a relative path are found beside it, as a
   browser finds them; an in-line one goes on its standard input.

   A form made is kept, for the same picture again: by its page and its
   bytes, whatever its name, since an in-line picture may have a file's
   name and other bytes, and two names may hold the same picture. An
   SVG file's name counts too, since what it names by a relative path
   is found from it.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, Out := DpostOut, P := PdfFile,
  Pic := DpostPicture, Image := DpdfImage, PdfRead, RoffArgs, RoffPipe,
  UnixProcesses;

CONST
  (* what a picture is, by its first bytes *)
  KindPS = 0; KindPDF = 1; KindJPEG = 2; KindPNG = 3; KindSVG = 4;
  (* how far into a file "%PDF-" may be, as PDF readers allow *)
  PdfSearch = 1024;
  (* how far into a file an SVG's svg element may begin *)
  SvgSearch = 4096;

TYPE
  (* a picture made a form: object num, drawing its picture's box
     llx, lly, urx, ury moved by (dx, dy) *)
  Form* = RECORD
    num*: LONGINT;
    llx*, lly*, urx*, ury*, dx*, dy*: LONGREAL
  END;

  (* a form made, or a PDF read, for a picture: its name, page and
     bytes, data[0 .. n-1] *)
  Made = POINTER TO MadeDesc;
  MadeDesc = RECORD
    name, data: S.String;
    n: LONGINT;
    page: INTEGER;
    file: BOOLEAN;
    form: Form;
    next: Made
  END;

  Read = POINTER TO ReadDesc;
  ReadDesc = RECORD
    name, data: S.String;
    n: LONGINT;
    doc: PdfRead.Doc;
    next: Read
  END;

VAR
  made: Made;
  read: Read;
  listener: Pic.Listener;

(* Whether data[0 .. n-1] and b[0 .. m-1] are the same bytes *)
PROCEDURE Same(a: S.String; n: LONGINT; b: S.String; m: LONGINT): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF (n # m) THEN RETURN FALSE END;
  IF a = b THEN RETURN TRUE END;
  i := 0;
  WHILE (i < n) & (a[i] = b[i]) DO INC(i) END;
  RETURN i = n
END Same;

(* Whether data[at ..] begins with s *)
PROCEDURE At(VAR sp: Pic.Spec; at: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (at + i < sp.n) & (sp.data[at + i] = s[i]) DO INC(i) END;
  RETURN s[i] = 0X
END At;

(* Whether sp's picture is XML whose first element is svg, within
   SvgSearch bytes: after a byte-order mark, white space, processing
   instructions, comments and a document type declaration *)
PROCEDURE IsSvg(VAR sp: Pic.Spec): BOOLEAN;
  VAR i, end, depth: LONGINT; c: CHAR;

  (* i moved past the first s after it, within end; FALSE if none *)
  PROCEDURE Past(s-: ARRAY OF CHAR): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    WHILE (i < end) & ~At(sp, i, s) DO INC(i) END;
    IF i >= end THEN RETURN FALSE END;
    k := 0;
    WHILE s[k] # 0X DO INC(k) END;
    INC(i, k);
    RETURN TRUE
  END Past;

BEGIN
  end := sp.n;
  IF end > SvgSearch THEN end := SvgSearch END;
  i := 0;
  IF (sp.n >= 3) & (sp.data[0] = 0EFX) & (sp.data[1] = 0BBX) & (sp.data[2] = 0BFX) THEN
    i := 3
  END;
  LOOP
    WHILE (i < end) & ((sp.data[i] = " ") OR (sp.data[i] = 09X)
        OR (sp.data[i] = 0AX) OR (sp.data[i] = 0DX)) DO
      INC(i)
    END;
    IF (i >= end) OR (sp.data[i] # "<") THEN RETURN FALSE END;
    IF At(sp, i, "<?") THEN
      INC(i, 2); IF ~Past("?>") THEN RETURN FALSE END
    ELSIF At(sp, i, "<!--") THEN
      INC(i, 4); IF ~Past("-->") THEN RETURN FALSE END
    ELSIF At(sp, i, "<!") THEN  (* a declaration, its subset in [] *)
      INC(i, 2); depth := 0;
      WHILE (i < end) & ((sp.data[i] # ">") OR (depth > 0)) DO
        IF sp.data[i] = "[" THEN INC(depth)
        ELSIF (sp.data[i] = "]") & (depth > 0) THEN DEC(depth)
        END;
        INC(i)
      END;
      IF i >= end THEN RETURN FALSE END;
      INC(i)
    ELSE
      IF ~At(sp, i, "<svg") OR (i + 4 >= sp.n) THEN RETURN FALSE END;
      c := sp.data[i + 4];
      RETURN (c = " ") OR (c = 09X) OR (c = 0AX) OR (c = 0DX) OR (c = ">")
        OR (c = "/")
    END
  END
END IsSvg;

(* What sp's picture is *)
PROCEDURE Kind(VAR sp: Pic.Spec): INTEGER;
  VAR i: LONGINT; png: ARRAY 9 OF CHAR;
BEGIN
  png[0] := 89X; png[1] := "P"; png[2] := "N"; png[3] := "G"; png[4] := 0DX;
  png[5] := 0AX; png[6] := 1AX; png[7] := 0AX; png[8] := 0X;
  IF (sp.n >= 3) & (sp.data[0] = 0FFX) & (sp.data[1] = 0D8X) & (sp.data[2] = 0FFX) THEN
    RETURN KindJPEG
  ELSIF At(sp, 0, png) THEN RETURN KindPNG
  ELSIF (sp.n >= 2) & (sp.data[0] = 1FX) & (sp.data[1] = 8BX) OR IsSvg(sp) THEN
    (* gzipped: an .svgz, since PostScript gzipped can't be drawn *)
    RETURN KindSVG
  END;
  i := 0;
  WHILE (i < PdfSearch) & (i < sp.n) DO
    IF (sp.data[i] = "%") & At(sp, i, "%PDF-") THEN RETURN KindPDF END;
    INC(i)
  END;
  RETURN KindPS
END Kind;

(* s's bytes as a string, with a 0X after them *)
PROCEDURE Flatten(s: Out.Stream; VAR t: S.String; VAR n: LONGINT);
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

(* The PDF picture sp's document, read once *)
PROCEDURE Doc(VAR sp: Pic.Spec; VAR d: PdfRead.Doc; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR r: Read;
BEGIN
  r := read;
  WHILE (r # NIL) & ~Same(r.data, r.n, sp.data, sp.n) DO
    r := r.next
  END;
  IF r = NIL THEN
    IF ~PdfRead.Open(sp.data, sp.n, d, why) THEN RETURN FALSE END;
    NEW(r); r.name := sp.name; r.data := sp.data; r.n := sp.n; r.doc := d;
    r.next := read; read := r
  END;
  d := r.doc;
  RETURN TRUE
END Doc;

(* The PDF picture sp's page made a form in f *)
PROCEDURE FromPdf(VAR sp: Pic.Spec; f: P.File; VAR form: Form;
    VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR d: PdfRead.Doc; box: ARRAY 4 OF LONGREAL; o: Out.Stream; t: S.String; n: LONGINT;
BEGIN
  IF ~Doc(sp, d, why) THEN RETURN FALSE END;
  IF (sp.page < 1) OR (sp.page > PdfRead.PageCount(d)) THEN
    o := Out.New(); Out.String(o, "has no page "); Out.Int(o, sp.page);
    Out.String(o, " (it has "); Out.Int(o, PdfRead.PageCount(d));
    Out.String(o, ")"); Flatten(o, t, n); COPY(t^, why);
    RETURN FALSE
  END;
  IF ~PdfRead.Form(d, sp.page, f, form.num, box, why) THEN RETURN FALSE END;
  form.llx := box[0]; form.lly := box[1]; form.urx := box[2]; form.ury := box[3];
  form.dx := 0; form.dy := 0;
  RETURN TRUE
END FromPdf;

(* The first line of program prog's message, or what its ending says *)
PROCEDURE Failed(prog-: ARRAY OF CHAR; VAR r: RoffPipe.Result; VAR why: ARRAY OF CHAR);
  VAR i, n: LONGINT; o: Out.Stream; t: S.String;
BEGIN
  o := Out.New();
  IF ~r.exited THEN
    Out.String(o, "can't be made PDF: "); Out.String(o, prog);
    Out.String(o, " was ended by a signal")
  ELSIF r.status = 127 THEN
    Out.String(o, "can't be made PDF: "); Out.String(o, prog);
    Out.String(o, " can't be run")
  ELSE
    Out.String(o, "makes "); Out.String(o, prog); Out.String(o, " fail");
    i := 0;
    WHILE (i < r.nerr) & (r.err[i] # 0AX) DO INC(i) END;
    IF i > 0 THEN Out.String(o, ": "); Out.Slice(o, r.err^, 0, i) END
  END;
  Flatten(o, t, n); COPY(t^, why)
END Failed;

(* The PostScript picture sp made a PDF by gs, and its page a form in
   f, moved back to where the picture's bounding box is *)
PROCEDURE FromPs(VAR sp: Pic.Spec; f: P.File; compress: BOOLEAN; VAR form: Form;
    VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR
    lay: Pic.Layout; ps, prog: Out.Stream; data, text, t: S.String; n, len: LONGINT;
    w, h: LONGREAL; cmd: UnixProcesses.Command; r: RoffPipe.Result;
    d: PdfRead.Doc; box: ARRAY 4 OF LONGREAL;

  PROCEDURE Arg(name-: ARRAY OF CHAR; x: LONGREAL);
    VAR o: Out.Stream; t: S.String; k: LONGINT;
  BEGIN
    o := Out.New(); Out.String(o, name); P.Real(o, x, 4);
    Flatten(o, t, k); UnixProcesses.Add(cmd, t^)
  END Arg;

BEGIN
  Pic.Scan(sp, listener, lay);
  w := lay.urx - lay.llx; h := lay.ury - lay.lly;
  IF (w <= 0) OR (h <= 0) THEN COPY("has an empty bounding box", why); RETURN FALSE END;
  ps := Out.New(); Pic.Copy(ps, sp, lay); Flatten(ps, data, n);

  prog := Out.New();
  Out.String(prog, "/dpdf$in (%stdin) (r) file def save /dpdf$save exch def ");
  Out.String(prog, "userdict begin /showpage {} def /copypage {} def ");
  Out.String(prog, "/erasepage {} def /quit {} def end ");
  P.Real(prog, -lay.llx, 4); Out.Char(prog, " ");
  P.Real(prog, -lay.lly, 4); Out.String(prog, " translate ");
  Out.String(prog, "dpdf$in cvx stopped { (%stderr) (w) file dup ");
  Out.String(prog, "(PostScript error /) writestring dup $error /errorname get ");
  Out.String(prog, "256 string cvs writestring dup ( in ) writestring dup ");
  Out.String(prog, "$error /command get 256 string cvs writestring dup (\n) ");
  Out.String(prog, "writestring flushfile true } { false } ifelse ");
  (* the rest of the picture read; the failure kept, the stack cleared
     and the save restored; then the page shown, or gs made to fail *)
  Out.String(prog, "userdict /dpdf$bad 3 -1 roll put { userdict /dpdf$in get ");
  Out.String(prog, "{ dup 65535 string readstring exch pop not { exit } if } loop ");
  Out.String(prog, "pop } stopped pop cleardictstack clear userdict /dpdf$bad get ");
  Out.String(prog, "userdict /dpdf$save get restore { dpdf$failed } { showpage } ifelse");
  Flatten(prog, text, len);

  cmd := UnixProcesses.NewCommand("gs");
  UnixProcesses.Add(cmd, "-q"); UnixProcesses.Add(cmd, "-dSAFER");
  UnixProcesses.Add(cmd, "-dBATCH"); UnixProcesses.Add(cmd, "-dNOPAUSE");
  UnixProcesses.Add(cmd, "-sDEVICE=pdfwrite");
  UnixProcesses.Add(cmd, "-dAutoRotatePages=/None");
  IF ~compress THEN
    UnixProcesses.Add(cmd, "-dCompressPages=false");
    UnixProcesses.Add(cmd, "-dCompressStreams=false");
    UnixProcesses.Add(cmd, "-dCompressFonts=false");
    UnixProcesses.Add(cmd, "-dEncodeColorImages=false");
    UnixProcesses.Add(cmd, "-dEncodeGrayImages=false");
    UnixProcesses.Add(cmd, "-dEncodeMonoImages=false")
  END;
  Arg("-dDEVICEWIDTHPOINTS=", w); Arg("-dDEVICEHEIGHTPOINTS=", h);
  UnixProcesses.Add(cmd, "-dFIXEDMEDIA");
  UnixProcesses.Add(cmd, "-sOutputFile=-");
  UnixProcesses.Add(cmd, "-c"); UnixProcesses.Add(cmd, text^);
  IF ~RoffPipe.Run(cmd, data, n, r, why) THEN
    t := S.Concat("can't be made PDF: ", why); COPY(t^, why); RETURN FALSE
  END;
  IF ~r.exited OR (r.status # 0) THEN Failed("gs", r, why); RETURN FALSE END;
  IF ~PdfRead.Open(r.out, r.nout, d, why) OR ~PdfRead.Form(d, 1, f, form.num, box, why) THEN
    t := S.Concat("can't be made PDF: gs's PDF ", why); COPY(t^, why); RETURN FALSE
  END;
  form.llx := lay.llx; form.lly := lay.lly; form.urx := lay.urx; form.ury := lay.ury;
  form.dx := lay.llx; form.dy := lay.lly;
  RETURN TRUE
END FromPs;

(* The SVG picture sp made a PDF by rsvg-convert, or RSVG_CONVERT's
   program, and its page a form in f *)
PROCEDURE FromSvg(VAR sp: Pic.Spec; f: P.File; VAR form: Form;
    VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR
    prog, t: S.String; cmd: UnixProcesses.Command; r: RoffPipe.Result;
    d: PdfRead.Doc; box: ARRAY 4 OF LONGREAL; o: Out.Stream; n: LONGINT;
BEGIN
  IF sp.page # 1 THEN
    o := Out.New(); Out.String(o, "has no page "); Out.Int(o, sp.page);
    Out.String(o, " (it has 1)"); Flatten(o, t, n); COPY(t^, why);
    RETURN FALSE
  END;
  prog := RoffArgs.Getenv("RSVG_CONVERT");
  IF (prog = NIL) OR (prog[0] = 0X) THEN prog := S.New("rsvg-convert") END;
  cmd := UnixProcesses.NewCommand(prog^);
  UnixProcesses.Add(cmd, "-f"); UnixProcesses.Add(cmd, "pdf");
  IF sp.file THEN
    (* "--", so that a name begun with "-" is a file's *)
    UnixProcesses.Add(cmd, "--"); UnixProcesses.Add(cmd, sp.name^);
    t := S.New(""); n := 0
  ELSE t := sp.data; n := sp.n
  END;
  IF ~RoffPipe.Run(cmd, t, n, r, why) THEN
    t := S.Concat("can't be made PDF: ", why); COPY(t^, why); RETURN FALSE
  END;
  IF ~r.exited OR (r.status # 0) THEN Failed(prog^, r, why); RETURN FALSE END;
  IF ~PdfRead.Open(r.out, r.nout, d, why) OR ~PdfRead.Form(d, 1, f, form.num, box, why) THEN
    o := Out.New(); Out.String(o, "can't be made PDF: "); Out.String(o, prog^);
    Out.String(o, "'s PDF "); Out.String(o, why); Flatten(o, t, n); COPY(t^, why);
    RETURN FALSE
  END;
  form.llx := box[0]; form.lly := box[1]; form.urx := box[2]; form.ury := box[3];
  form.dx := 0; form.dy := 0;
  RETURN TRUE
END FromSvg;

(* The JPEG or PNG picture sp made an image in f, drawn by a form; it
   has one page *)
PROCEDURE FromImage(VAR sp: Pic.Spec; f: P.File; compress: BOOLEAN; kind: INTEGER;
    VAR form: Form; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR box: ARRAY 4 OF LONGREAL; o: Out.Stream; t: S.String; n: LONGINT; ok: BOOLEAN;
BEGIN
  IF sp.page # 1 THEN
    o := Out.New(); Out.String(o, "has no page "); Out.Int(o, sp.page);
    Out.String(o, " (it has 1)"); Flatten(o, t, n); COPY(t^, why);
    RETURN FALSE
  END;
  IF kind = KindJPEG THEN ok := Image.Jpeg(sp.data^, sp.n, f, form.num, box, why)
  ELSE ok := Image.Png(sp.data^, sp.n, f, compress, form.num, box, why)
  END;
  IF ok THEN
    form.llx := box[0]; form.lly := box[1]; form.urx := box[2]; form.ury := box[3];
    form.dx := 0; form.dy := 0
  END;
  RETURN ok
END FromImage;

(* sp's picture made a form in f, or the one made before for it;
   FALSE, with why, if it can't be. compress FALSE asks gs not to
   compress. *)
PROCEDURE Make*(VAR sp: Pic.Spec; f: P.File; compress: BOOLEAN; VAR form: Form;
    VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR m: Made; ok: BOOLEAN; kind: INTEGER;
BEGIN
  kind := Kind(sp);
  m := made;
  (* the same bytes and page are the same picture, whatever its name *)
  WHILE (m # NIL) & ~((m.page = sp.page) & Same(m.data, m.n, sp.data, sp.n)
      & ((kind # KindSVG) OR (m.file = sp.file)
        & (~sp.file OR S.Equal(m.name^, sp.name^)))) DO
    m := m.next
  END;
  IF m # NIL THEN form := m.form; RETURN TRUE END;
  CASE kind OF
  | KindPDF: ok := FromPdf(sp, f, form, why)
  | KindPS: ok := FromPs(sp, f, compress, form, why)
  | KindJPEG, KindPNG: ok := FromImage(sp, f, compress, kind, form, why)
  | KindSVG: ok := FromSvg(sp, f, form, why)
  END;
  IF ok THEN
    NEW(m); m.name := sp.name; m.data := sp.data; m.n := sp.n; m.page := sp.page;
    m.file := sp.file;
    m.form := form; m.next := made; made := m
  END;
  RETURN ok
END Make;

BEGIN
  NEW(listener)
END DpdfPicture.
