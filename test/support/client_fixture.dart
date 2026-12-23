import 'dart:async';
import 'dart:convert';
import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/edge_tts.dart' show createEdgeTtsForTesting;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'fake_connection.dart';

class ClientFixture {
  final connections = <FakeConnection>[];
  final requests = <TtsUtterance>[];
  void Function(FakeConnection connection, TtsUtterance utterance)? respond;
  late final EdgeTts client;

  // 旧会话用例按建连记录 utterance，复用用例显式设置空闲期并按发送次数断言。
  ClientFixture({Duration idleTimeout = Duration.zero}) {
    client = createEdgeTtsForTesting(
      options: TtsClientOptions(connectionIdleTimeout: idleTimeout),
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode([
            {
              'Name':
                  'Microsoft Server Speech Text to Speech Voice (zh-CN, XiaoxiaoNeural)',
              'ShortName': 'zh-CN-XiaoxiaoNeural',
              'Locale': 'zh-CN',
              'Gender': 'Female',
              'Status': 'GA',
            },
          ]),
          200,
        ),
      ),
      connectionFactory: (utterance) {
        requests.add(utterance);
        final connection = FakeConnection();
        connections.add(connection);
        connection.onRequest = (c) => respond?.call(c, utterance);
        return connection;
      },
    );
  }
}

void boundary(FakeConnection connection, String text, {int offset = 0}) {
  connection.controller!.add(
    'Path:audio.metadata\r\n\r\n${jsonEncode({
      'Metadata': [
        {
          'Type': 'SentenceBoundary',
          'Data': {
            'Offset': offset,
            'Duration': 1000000,
            'text': {'Text': text, 'Length': text.length, 'BoundaryType': 'SentenceBoundary'},
          },
        },
      ],
    })}',
  );
}

Future<void> settle() => Future<void>.delayed(Duration.zero);
TtsUtterance input(String id) => TtsUtterance(id: id, text: 'Text for $id');
