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
  Pic := DpostPicture, Image := DpdfImage, Convert := DpostConvert, PdfRead,
  RoffPipe, UnixProcesses;

CONST
  KindPS = Pic.KindPS; KindPDF = Pic.KindPDF; KindJPEG = Pic.KindJPEG;
  KindPNG = Pic.KindPNG; KindSVG = Pic.KindSVG;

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

(* The PDF picture sp's document, read once *)
PROCEDURE Doc(VAR sp: Pic.Spec; VAR d: PdfRead.Doc; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR r: Read;
BEGIN
  r := read;
  WHILE (r # NIL) & ~Convert.Same(r.data, r.n, sp.data, sp.n) DO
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
  VAR d: PdfRead.Doc; box: ARRAY 4 OF LONGREAL;
BEGIN
  IF ~Doc(sp, d, why) THEN RETURN FALSE END;
  IF (sp.page < 1) OR (sp.page > PdfRead.PageCount(d)) THEN
    Convert.NoPage(sp.page, PdfRead.PageCount(d), why);
    RETURN FALSE
  END;
  IF ~PdfRead.Form(d, sp.page, f, form.num, box, why) THEN RETURN FALSE END;
  form.llx := box[0]; form.lly := box[1]; form.urx := box[2]; form.ury := box[3];
  form.dx := 0; form.dy := 0;
  RETURN TRUE
END FromPdf;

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
    Convert.Flatten(o, t, k); UnixProcesses.Add(cmd, t^)
  END Arg;

BEGIN
  Pic.Scan(sp, listener, lay);
  w := lay.urx - lay.llx; h := lay.ury - lay.lly;
  IF (w <= 0) OR (h <= 0) THEN COPY("has an empty bounding box", why); RETURN FALSE END;
  ps := Out.New(); Pic.Copy(ps, sp, lay); Convert.Flatten(ps, data, n);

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
  Convert.Flatten(prog, text, len);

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
  IF ~r.exited OR (r.status # 0) THEN Convert.Failed("gs", "PDF", r, why); RETURN FALSE END;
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
    Convert.NoPage(sp.page, 1, why);
    RETURN FALSE
  END;
  prog := Convert.Program("RSVG_CONVERT", "rsvg-convert");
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
  IF ~r.exited OR (r.status # 0) THEN Convert.Failed(prog^, "PDF", r, why); RETURN FALSE END;
  IF ~PdfRead.Open(r.out, r.nout, d, why) OR ~PdfRead.Form(d, 1, f, form.num, box, why) THEN
    o := Out.New(); Out.String(o, "can't be made PDF: "); Out.String(o, prog^);
    Out.String(o, "'s PDF "); Out.String(o, why); Convert.Flatten(o, t, n); COPY(t^, why);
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
  VAR box: ARRAY 4 OF LONGREAL; ok: BOOLEAN;
BEGIN
  IF sp.page # 1 THEN
    Convert.NoPage(sp.page, 1, why);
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
  kind := Pic.Kind(sp);
  m := made;
  (* the same bytes and page are the same picture, whatever its name *)
  WHILE (m # NIL) & ~((m.page = sp.page) & Convert.Same(m.data, m.n, sp.data, sp.n)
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
