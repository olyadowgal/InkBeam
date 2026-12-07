extension ListExtensions<T> on List<T> {
  /// A copy of this list without the first element equal to [element].
  List<T> operator -(T element) => [...this]..remove(element);
}
