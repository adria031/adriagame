export function restoreDrawing(storage, key, server) {
  const snapshot = server ?? {revision:0, strokes:[]};
  try {
    const cached = JSON.parse(storage.getItem(key));
    if (Number.isSafeInteger(cached?.revision) && cached.revision > snapshot.revision && Array.isArray(cached.strokes)) {
      return cached;
    }
  } catch {
    // Server drafts remain available when storage is disabled.
  }
  return snapshot;
}

export function storeDrawing(storage, key, snapshot) {
  try {
    storage.setItem(key, JSON.stringify(snapshot));
  } catch {
    // A full browser store does not prevent server autosave.
  }
}
