import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/error_message.dart';
import '../../core/format.dart';
import 'customer.dart';
import 'customer_repository.dart';
import 'new_customer_dialog.dart';

/// 고객을 검색해서 고르는 화면. 고르면 그 [Customer]를 결과로 돌려주며 닫힌다.
/// 처음 온 손님이면 아래 버튼으로 바로 새 고객을 등록하고 선택까지 한 번에 끝낸다.
class CustomerPickerPage extends StatefulWidget {
  const CustomerPickerPage({super.key, required this.repository});

  final CustomerRepository repository;

  @override
  State<CustomerPickerPage> createState() => _CustomerPickerPageState();
}

class _CustomerPickerPageState extends State<CustomerPickerPage> {
  Timer? _debounce;
  late Future<List<Customer>> _results = widget.repository.search('');

  @override
  void dispose() {
    _debounce?.cancel(); // 화면이 닫힌 뒤에 타이머가 터지지 않게 정리한다
    super.dispose();
  }

  /// 글자를 입력할 때마다 서버를 부르지 않도록, 입력이 0.3초 멈추면 그때 검색한다. (디바운스)
  void _onChanged(String keyword) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      setState(() {
        _results = widget.repository.search(keyword);
      });
    });
  }

  Future<void> _registerNew() async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => NewCustomerDialog(repository: widget.repository),
    );
    // 등록에 성공했으면 그 고객을 바로 선택한 것으로 보고 닫는다.
    if (created != null && mounted) Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('고객 선택')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '이름 또는 전화번호 뒷자리',
                border: OutlineInputBorder(),
              ),
              onChanged: _onChanged,
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Customer>>(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text(errorMessage(snapshot.error!)));
                }
                final customers = snapshot.data!;
                if (customers.isEmpty) {
                  return const Center(child: Text('찾는 고객이 없어요.'));
                }
                return ListView.builder(
                  itemCount: customers.length,
                  itemBuilder: (context, index) {
                    final c = customers[index];
                    return ListTile(
                      title: Text(c.name),
                      subtitle: Text(
                        c.memo == null
                            ? formatPhone(c.phone)
                            : '${formatPhone(c.phone)} · ${c.memo}',
                      ),
                      onTap: () => Navigator.of(context).pop(c),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _registerNew,
        icon: const Icon(Icons.person_add),
        label: const Text('새 고객 등록'),
      ),
    );
  }
}
