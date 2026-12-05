(() => {
  const bundle = new URL("vendor/ocr", document.baseURI).href;
  let library;

  function loadLibrary() {
    if (window.Tesseract) return Promise.resolve(window.Tesseract);
    if (library) return library;
    library = new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = bundle + "/tesseract.min.js";
      const finish = (error) => {
        clearTimeout(timer);
        if (error) {
          script.remove();
          reject(error);
        } else {
          resolve(window.Tesseract);
        }
      };
      const timer = setTimeout(() => finish(new Error("OCR library timed out")), 8_000);
      script.onload = () => finish(window.Tesseract ? null : new Error("OCR library is unavailable"));
      script.onerror = () => finish(new Error("Could not load the OCR library"));
      document.head.append(script);
    }).catch((error) => {
      library = undefined;
      throw error;
    });
    return library;
  }

  window.privacyLensRecognize = async (bytes) => {
    const tesseract = await loadLibrary();
    let worker;
    let stopped = false;
    let timer;
    const imageUrl = URL.createObjectURL(new Blob([bytes], { type: "image/png" }));
    const deadline = new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error("Local OCR timed out")), 20_000);
    });

    async function recognize() {
      const created = await tesseract.createWorker("eng", 1, {
        workerPath: bundle + "/worker.min.js",
        workerBlobURL: false,
        corePath: bundle,
        langPath: bundle,
      });
      if (stopped) {
        await created.terminate();
        return [];
      }
      worker = created;
      const { data } = await worker.recognize(imageUrl, {}, { blocks: true });
      const lines = data.lines ?? (data.blocks ?? []).flatMap((block) =>
        (block.paragraphs ?? []).flatMap((paragraph) => paragraph.lines ?? []));
      return lines.filter(({ text, bbox }) => text && bbox)
        .map(({ text, bbox, words }) => ({
          text,
          ...bbox,
          words: (words ?? []).filter((word) => word.text && word.bbox)
            .map((word) => ({ text: word.text, ...word.bbox })),
        }));
    }

    try {
      return await Promise.race([recognize(), deadline]);
    } finally {
      stopped = true;
      clearTimeout(timer);
      URL.revokeObjectURL(imageUrl);
      if (worker) await worker.terminate().catch(() => {});
    }
  };
})();
