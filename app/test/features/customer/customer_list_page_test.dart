import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hairdesk/core/api_client.dart';
import 'package:hairdesk/features/customer/customer_list_page.dart';

import '../../support/fakes.dart';

/// 고객 목록·검색 화면 테스트. 고객 45명(고객01~고객45)을 가짜 저장소에 두고, 20명씩 끊어 받는 동작을 본다.
FakeCustomerRepository _repo({int count = 45}) => FakeCustomerRepository([
      for (var i = 1; i <= count; i++)
        customerOf(i, '고객${i.toString().padLeft(2, '0')}', '0101000${1000 + i}'),
    ]);

/// 화면을 아주 길게(5000px) 만들어서 줄이 모두 그려지게 한다. (ListView는 보이는 줄만 만들기 때문)
Future<void> _pump(WidgetTester tester, FakeCustomerRepository repo, {Size? size}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size ?? const Size(800, 5000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: CustomerListPage(repository: repo)));
  await tester.pumpAndSettle();
}

/// 검색어를 입력하고 디바운스(0.3초)가 지나도록 기다린다.
Future<void> _search(WidgetTester tester, String keyword) async {
  await tester.enterText(find.byType(TextField), keyword);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('처음 열면 이름순 첫 20명과 전체 인원수를 보여준다', (tester) async {
    await _pump(tester, _repo());

    expect(find.text('전체 45명'), findsOneWidget);
    expect(find.text('고객01'), findsOneWidget);
    expect(find.text('고객20'), findsOneWidget);
    expect(find.text('고객21'), findsNothing); // 21번째부터는 "더 보기" 뒤
    expect(find.text('20명 더 보기'), findsOneWidget);
    expect(find.text('010-1000-1001'), findsOneWidget); // 번호는 하이픈을 붙여 보여준다
  });

  testWidgets('검색어는 입력이 멈춘 뒤에 한 번만 서버에 묻고, 결과 인원수를 보여준다 (디바운스)', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);

    await tester.enterText(find.byType(TextField), '고');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), '고객');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), '고객4');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(repo.pageRequests, [('', 0, 20), ('고객4', 0, 20)]); // 처음 전체 + 최종 검색어 한 번
    expect(find.text('검색 결과 6명'), findsOneWidget); // 고객40~고객45
    expect(find.text('고객40'), findsOneWidget);
    expect(find.text('고객01'), findsNothing);
  });

  testWidgets('"더 보기"를 누르면 다음 20명이 아래에 이어 붙고, 마지막까지 받으면 버튼이 사라진다', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);

    await tester.tap(find.text('20명 더 보기'));
    await tester.pumpAndSettle();

    expect(find.text('고객01'), findsOneWidget); // 앞의 20명도 그대로
    expect(find.text('고객21'), findsOneWidget);
    expect(find.text('고객40'), findsOneWidget);
    expect(find.text('고객41'), findsNothing);
    expect(repo.pageRequests.last, ('', 1, 20));
    expect(find.text('5명 더 보기'), findsOneWidget); // 남은 인원이 20명보다 적으면 그 수만큼

    await tester.tap(find.text('5명 더 보기'));
    await tester.pumpAndSettle();

    expect(find.text('고객45'), findsOneWidget);
    expect(find.textContaining('더 보기'), findsNothing); // 더 받을 게 없다
    expect(find.text('전체 45명'), findsOneWidget);
  });

  testWidgets('"더 보기" 뒤에 검색어를 바꾸면 처음 쪽부터 다시 시작한다', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);
    await tester.tap(find.text('20명 더 보기'));
    await tester.pumpAndSettle();

    await _search(tester, '고객3');

    expect(repo.pageRequests.last, ('고객3', 0, 20)); // 1쪽이 아니라 0쪽
    expect(find.text('검색 결과 10명'), findsOneWidget); // 고객30~고객39
    expect(find.text('고객30'), findsOneWidget);
    expect(find.text('고객21'), findsNothing); // 이전 목록이 남아 있지 않다
  });

  testWidgets('검색 결과가 없으면 안내한다', (tester) async {
    await _pump(tester, _repo());

    await _search(tester, '없는사람');

    expect(find.text('찾는 고객이 없어요.'), findsOneWidget);
  });

  testWidgets('고객이 한 명도 없으면 등록 안내를 한다', (tester) async {
    await _pump(tester, _repo(count: 0));

    expect(find.text('아직 등록된 고객이 없어요.'), findsOneWidget);
  });

  testWidgets('서버 오류면 이유와 "다시 시도"가 나오고, 누르면 다시 불러온다', (tester) async {
    final repo = _repo()..failOnSearchPage = ApiException(500, '서버에 문제가 생겼어요');
    await _pump(tester, repo);

    expect(find.text('서버에 문제가 생겼어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);

    repo.failOnSearchPage = null; // 서버가 회복됐다
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(find.text('전체 45명'), findsOneWidget);
    expect(find.text('고객01'), findsOneWidget);
  });

  testWidgets('"더 보기"가 실패하면 받아 둔 목록은 그대로 두고 안내만 한 뒤 다시 누를 수 있다', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);

    repo.failOnSearchPage = ApiException(500, '서버에 문제가 생겼어요');
    await tester.tap(find.text('20명 더 보기'));
    await tester.pumpAndSettle();

    expect(find.text('서버에 문제가 생겼어요'), findsOneWidget); // 스낵바 안내
    expect(find.text('고객20'), findsOneWidget); // 이미 받은 목록은 그대로
    expect(find.text('20명 더 보기'), findsOneWidget); // 다시 누를 수 있다

    repo.failOnSearchPage = null;
    await tester.tap(find.text('20명 더 보기'));
    await tester.pumpAndSettle();

    expect(find.text('고객21'), findsOneWidget);
  });

  testWidgets('새 고객을 등록하면 목록을 다시 불러와서 새 고객이 보인다', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);
    final requestsBefore = repo.pageRequests.length;

    await tester.tap(find.text('새 고객 등록'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, '이름'), '가나다');
    await tester.enterText(find.widgetWithText(TextFormField, '휴대폰 번호'), '010-5555-6666');
    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();

    expect(repo.created.single.name, '가나다');
    expect(repo.pageRequests.length, requestsBefore + 1); // 목록을 새로 불러왔다
    expect(find.text('전체 46명'), findsOneWidget);
    expect(find.text('가나다'), findsOneWidget); // 이름순이라 맨 앞
    expect(find.text('가나다 고객을 등록했어요'), findsOneWidget);
  });

  testWidgets('이전 검색의 늦은 응답이 최신 검색 결과를 덮어쓰지 않는다', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);
    final slow = repo.gates['고객4'] = Completer<void>(); // "고객4" 검색의 응답을 붙잡아 둔다

    await tester.enterText(find.byType(TextField), '고객4');
    await tester.pump(const Duration(milliseconds: 400)); // 요청이 나갔지만 응답은 아직
    await _search(tester, '고객3'); // 그 사이 새 검색: 이쪽이 먼저 도착한다
    expect(find.text('검색 결과 10명'), findsOneWidget);

    slow.complete(); // 이제 이전 검색("고객4")의 응답이 늦게 도착한다
    await tester.pumpAndSettle();

    expect(find.text('검색 결과 10명'), findsOneWidget); // 여전히 "고객3" 결과
    expect(find.text('고객30'), findsOneWidget);
    expect(find.text('고객40'), findsNothing);
  });

  testWidgets('"더 보기" 응답이 늦는 사이 검색어를 바꾸면, 늦게 온 다음 쪽이 새 검색 결과에 섞이지 않는다', (tester) async {
    final repo = _repo();
    await _pump(tester, repo);
    final slow = repo.gates[''] = Completer<void>(); // 전체 목록의 다음 쪽 응답을 붙잡아 둔다

    await tester.tap(find.text('20명 더 보기')); // 요청이 나갔지만 응답은 아직
    await tester.pump();
    await _search(tester, '고객3'); // 그 사이 새 검색
    expect(find.text('검색 결과 10명'), findsOneWidget);

    slow.complete(); // 이제 이전 목록의 다음 쪽(고객21~40)이 늦게 도착한다
    await tester.pumpAndSettle();

    expect(find.text('검색 결과 10명'), findsOneWidget);
    expect(find.text('고객21'), findsNothing); // 이전 목록의 줄이 끼어들지 않았다
    expect(find.text('고객30'), findsOneWidget);
    expect(find.textContaining('더 보기'), findsNothing); // 새 검색은 10명뿐이라 더 볼 게 없다
  });

  testWidgets('줄을 누르면 상세 화면이 아직 준비 중이라고 안내한다', (tester) async {
    await _pump(tester, _repo());

    await tester.tap(find.text('고객03'));
    await tester.pump();

    expect(find.text('고객 상세 화면은 준비 중이에요'), findsOneWidget);
  });

  testWidgets('폰 폭(375)에서 긴 이름과 메모가 한 줄로 잘리고 넘침 에러가 없다', (tester) async {
    final repo = FakeCustomerRepository([
      customerOf(1, '아주아주아주아주아주아주아주아주긴이름의고객님', '01012345678',
          memo: '염색 알레르기가 있어서 반드시 패치 테스트를 먼저 하고 시술해야 하는 고객입니다'),
    ]);
    await _pump(tester, repo, size: const Size(375, 812));

    expect(tester.takeException(), isNull);
    expect(find.text('전체 1명'), findsOneWidget);
  });
}
