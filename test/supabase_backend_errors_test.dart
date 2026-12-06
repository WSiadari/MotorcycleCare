import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/data/backend.dart';
import 'package:motorcyclecare/data/supabase_backend.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The text of a failed login with Wi-Fi and mobile data off (the project name is made up).
const _offlineText = "ClientException with SocketException: Failed host lookup: 'abcdefgh.supabase.co' "
    '(OS Error: No address associated with hostname, errno = 7), '
    'uri=https://abcdefgh.supabase.co/auth/v1/token?grant_type=password';

const _offline = SupabaseBackend.offlineMessage;

void main() {
  group('offlineError', () {
    test('matches connectivity failures by type', () {
      for (final e in <Object>[
        AuthRetryableFetchException(message: _offlineText),
        const SocketException('Failed host lookup'),
        TimeoutException('no answer'),
      ]) {
        expect(SupabaseBackend.offlineError(e)?.message, _offline, reason: '$e');
      }
    });

    test('matches connectivity failures by their text', () {
      for (final text in [
        _offlineText,
        'SocketException: Connection refused',
        'Connection closed before full header was received',
        'Network is unreachable',
        'Operation timed out',
      ]) {
        expect(SupabaseBackend.offlineError(Exception(text))?.message, _offline, reason: text);
        expect(SupabaseBackend.offlineError(PostgrestException(message: text))?.message, _offline, reason: text);
      }
    });

    test('leaves other errors alone', () {
      expect(
          SupabaseBackend.offlineError(const AuthApiException('Invalid login credentials', statusCode: '400')), isNull);
      expect(
          SupabaseBackend.offlineError(const PostgrestException(message: 'Plate already used', code: 'P0001')), isNull);
      // a 5xx answer did reach the server
      expect(
          SupabaseBackend.offlineError(AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502')), isNull);
    });
  });

  group('auth errors', () {
    final offlineAuth = AuthRetryableFetchException(message: _offlineText);

    test('log in offline says there is no connection, without the address', () {
      final e = SupabaseBackend.signInError(offlineAuth);
      expect(e.message, _offline);
      expect(e.message, isNot(contains('supabase.co')));
    });

    test('log in keeps the recognised cases', () {
      expect(
          SupabaseBackend.signInError(const AuthApiException('Invalid login credentials', statusCode: '400')).message,
          'Email or password is incorrect. Please try again.');
      expect(SupabaseBackend.signInError(const AuthApiException('Email not confirmed', statusCode: '400')).message,
          'Confirm your email first. Open the link we sent to your inbox, then log in.');
    });

    test('registration and password reset offline say there is no connection', () {
      expect(SupabaseBackend.signUpError(offlineAuth).message, _offline);
      expect(SupabaseBackend.resetError(offlineAuth).message, _offline);
    });

    test('registration and password reset keep the recognised cases', () {
      expect(SupabaseBackend.signUpError(const AuthApiException('User already registered')).message,
          'An account with this email already exists. Log in instead.');
      expect(SupabaseBackend.resetError(const AuthApiException('Token has expired or is invalid')).message,
          resetCodeError);
      expect(SupabaseBackend.resetError(const AuthApiException('Too many', statusCode: '429')).message,
          'Too many requests. Wait a minute, then try again.');
    });

    test('other server messages are passed on, unless they hold an address', () {
      expect(SupabaseBackend.signInError(const AuthApiException('Signups not allowed for this instance')).message,
          'Signups not allowed for this instance');
      for (final e in [
        const AuthApiException('Redirect to https://example.supabase.co/auth/v1/verify failed'),
        AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502'),
      ]) {
        expect(SupabaseBackend.signInError(e).message, SupabaseBackend.genericMessage, reason: '$e');
        expect(SupabaseBackend.signUpError(e).message, SupabaseBackend.genericMessage, reason: '$e');
        expect(SupabaseBackend.resetError(e).message, SupabaseBackend.genericMessage, reason: '$e');
      }
    });
  });

  test('the messages are BackendExceptions the app shows as they are', () {
    expect(SupabaseBackend.offlineError(const SocketException('x')), isA<BackendException>());
  });
}
