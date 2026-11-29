import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/error_message.dart';
import '../../core/error_view.dart';
import '../../core/format.dart';
import 'customer.dart';
import 'customer_repository.dart';
import 'new_customer_dialog.dart';

/// 고객 목록·검색 화면. 이름순으로 20명씩 보여주고, 아래의 "더 보기"로 다음 20명을 이어 붙인다.
///
/// 고객 선택 화면(예약할 고객을 고르고 닫힘)과 달리, 이 화면은 고객을 "관리"하려고 여는 곳이다.
/// 줄을 누르면 고객 상세 화면이 열릴 자리인데, 상세 화면은 아직 없어서 안내만 띄운다.
class CustomerListPage extends StatefulWidget {
  const CustomerListPage({super.key, required this.repository});

  final CustomerRepository repository;

  @override
  State<CustomerListPage> createState() => _CustomerListPageState();
}

class _CustomerListPageState extends State<CustomerListPage> {
  static const _pageSize = 20;

  Timer? _debounce;
  String _keyword = '';

  final List<Customer> _customers = [];
  int _total = 0; // 서버가 알려 준 전체(검색 중이면 검색 결과) 인원수
  int _nextPage = 0; // 다음에 불러올 쪽
  bool _hasMore = false;

  bool _loading = true; // 처음/새 검색의 첫 쪽을 기다리는 중
  bool _loadingMore = false; // "더 보기"를 기다리는 중
  Object? _error; // 첫 쪽을 못 불러왔을 때만 쓴다

  /// 요청 번호. 새 검색이나 새로고침을 시작할 때마다 올린다.
  /// 늦게 도착한 "이전 검색"의 응답이 최신 목록을 덮어쓰지 못하게, 응답을 받을 때 번호를 확인한다.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadFirstPage();
  }

  @override
  void dispose() {
    _debounce?.cancel(); // 화면이 닫힌 뒤에 타이머가 터지지 않게 정리한다
    super.dispose();
  }

  /// 입력이 0.3초 멈추면 그때 검색한다. (글자마다 서버를 부르지 않으려는 디바운스)
  void _onChanged(String keyword) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _keyword = keyword.trim();
      _loadFirstPage();
    });
  }

  /// 현재 검색어로 목록을 처음(0쪽)부터 다시 불러온다.
  Future<void> _loadFirstPage() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      final page = await widget.repository.searchPage(_keyword, page: 0, size: _pageSize);
      if (!mounted || id != _requestId) return; // 그 사이 새 검색이 시작됐다: 이 응답은 버린다
      setState(() {
        _customers
          ..clear()
          ..addAll(page.items);
        _total = page.totalElements;
        _nextPage = 1;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// 다음 20명을 받아 목록 아래에 이어 붙인다.
  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final id = _requestId; // 번호를 올리지 않는다: 같은 검색의 이어 받기다
    setState(() => _loadingMore = true);
    try {
      final page = await widget.repository.searchPage(_keyword, page: _nextPage, size: _pageSize);
      if (!mounted || id != _requestId) return;
      setState(() {
        _customers.addAll(page.items);
        _total = page.totalElements;
        _nextPage += 1;
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() => _loadingMore = false);
      // 이미 받은 목록은 그대로 두고, 안내만 하고 다시 누를 수 있게 둔다.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  Future<void> _registerNew() async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => NewCustomerDialog(repository: widget.repository),
    );
    if (created == null || !mounted) return;
    _loadFirstPage(); // 새로 등록한 고객이 목록에 보이도록 다시 불러온다
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${created.name} 고객을 등록했어요')));
  }

  void _open(Customer customer) {
    // 고객 상세 화면이 생기면 여기서 연다.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('고객 상세 화면은 준비 중이에요')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('고객 관리')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '이름 또는 전화번호 뒷자리',
                border: OutlineInputBorder(),
              ),
              onChanged: _onChanged,
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _registerNew,
        icon: const Icon(Icons.person_add),
        label: const Text('새 고객 등록'),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorView(message: errorMessage(_error!), onRetry: _loadFirstPage);
    }
    if (_customers.isEmpty) {
      return Center(child: Text(_keyword.isEmpty ? '아직 등록된 고객이 없어요.' : '찾는 고객이 없어요.'));
    }

    final remaining = _total - _customers.length;
    return ListView(
      // 오른쪽 아래의 등록 버튼에 마지막 줄이 가려지지 않게 아래를 비워 둔다.
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            _keyword.isEmpty ? '전체 $_total명' : '검색 결과 $_total명',
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
        for (final c in _customers)
          ListTile(
            title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              c.memo == null ? formatPhone(c.phone) : '${formatPhone(c.phone)} · ${c.memo}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _open(c),
          ),
        if (_hasMore)
          Padding(
            padding: const EdgeInsets.all(12),
            child: OutlinedButton(
              onPressed: _loadingMore ? null : _loadMore,
              child: Text(_loadingMore
                  ? '불러오는 중...'
                  : '${remaining < _pageSize ? remaining : _pageSize}명 더 보기'),
            ),
          ),
      ],
    );
  }
}
