/// What the user chose in the Excluir página dialog (#133).
enum PageDeleteChoice {
  /// Delete nothing.
  cancel,

  /// Delete the page. Keep words and copy the balloon sentence onto them.
  keepWords,

  /// Delete the page and words that exist only on it.
  deleteWords,
}

/// How many Caderno words Sim will remove.
String pageDeleteExclusiveLabel(int count) {
  if (count <= 0) {
    return 'Nenhuma palavra será apagada.';
  }
  if (count == 1) {
    return '1 palavra será apagada.';
  }
  return '$count palavras serão apagadas.';
}
