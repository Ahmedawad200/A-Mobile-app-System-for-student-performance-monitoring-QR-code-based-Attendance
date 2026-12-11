class ProfileWrapper {
  final dynamic _data;

  ProfileWrapper(this._data);

  String get fullName {
    if (_data is Map) return _data['fullName'] ?? 'Unknown';
    return _data.fullName ?? 'Unknown';
  }

 }