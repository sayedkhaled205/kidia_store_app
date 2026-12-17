import 'package:html/parser.dart' as html;
import 'package:mobishop_store_app/features/cart/data/models/cart_json.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_error.dart';

class CartErrorModel {
  const CartErrorModel({
    required this.code,
    required this.message,
    this.statusCode,
  });

  factory CartErrorModel.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> data = CartJson.optionalObject(
      json['data'],
      'error.data',
    );
    final message = CartJson.text(json['message']);
    return CartErrorModel(
      code: CartJson.text(json['code']),
      message: message.contains('&') || message.contains('<')
          ? html.parseFragment(message).text ?? message
          : message,
      statusCode: CartJson.nullableInteger(data['status'] ?? json['status']),
    );
  }

  final String code;
  final String message;
  final int? statusCode;

  CartError toEntity() =>
      CartError(code: code, message: message, statusCode: statusCode);
}
