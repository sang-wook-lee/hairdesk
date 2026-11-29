import 'package:flutter/material.dart';

import '../../core/error_message.dart';
import 'customer.dart';
import 'customer_repository.dart';

/// 새 고객 등록 대화상자. 성공하면 등록된 [Customer]를 돌려주며 닫힌다.
/// 고객 선택 화면과 고객 목록 화면이 같이 쓴다. (원래 고객 선택 화면 안에 있던 것을 옮겼다)
class NewCustomerDialog extends StatefulWidget {
  const NewCustomerDialog({super.key, required this.repository});

  final CustomerRepository repository;

  @override
  State<NewCustomerDialog> createState() => _NewCustomerDialogState();
}

class _NewCustomerDialogState extends State<NewCustomerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _memo = TextEditingController();

  bool _saving = false;
  String? _error; // 서버가 거절한 이유 (예: 이미 등록된 고객)

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _memo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final memo = _memo.text.trim();
      final customer = await widget.repository.create(CustomerInput(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        memo: memo.isEmpty ? null : memo,
      ));
      if (!mounted) return;
      Navigator.of(context).pop(customer);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('새 고객 등록'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: '이름'),
              validator: (v) => (v == null || v.trim().isEmpty) ? '이름을 입력해 주세요' : null,
            ),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(labelText: '휴대폰 번호', hintText: '010-1234-5678'),
              keyboardType: TextInputType.phone,
              validator: (v) {
                // 하이픈이 있어도 되므로 숫자만 남겨서 본다. (서버도 같은 규칙으로 다시 검사한다)
                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                return RegExp(r'^01[016789]\d{7,8}$').hasMatch(digits)
                    ? null
                    : '올바른 휴대폰 번호를 입력해 주세요';
              },
            ),
            TextFormField(
              controller: _memo,
              decoration: const InputDecoration(labelText: '메모 (선택)'),
              maxLength: 1000,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '저장 중...' : '등록'),
        ),
      ],
    );
  }
}
