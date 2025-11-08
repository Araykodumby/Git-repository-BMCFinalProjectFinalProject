import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class CartItem {
  final String id;
  final String name;
  final double price;
  int quantity;

  CartItem({
    required this.id,
    required this.name,
    required this.price,
    this.quantity = 1,
  });

  // 1. A method to convert our CartItem object into a Map
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'price': price,
      'quantity': quantity,
    };
  }

  // 2. A factory constructor to create a CartItem from a Map
  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      id: json['id'] as String,
      name: json['name'] as String,
      price: (json['price'] as num).toDouble(),
      quantity: json['quantity'] as int,
    );
  }
}

class CartProvider with ChangeNotifier {
  // 4. Change this: _items is no longer final
  List<CartItem> _items = <CartItem>[];

  // 5. New properties for auth and database
  String? _userId; // Will hold the current user's ID
  StreamSubscription<User?>? _authSubscription; // To listen to auth changes

  // 6. Get Firebase instances
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  List<CartItem> get items => _items;

  // 4. We can leave the old 'totalPrice' getter for now,
  //    or delete it. Let's update 'itemCount' to be cleaner:
  int get itemCount {
    // This 'fold' is a cleaner way to sum a list.
    return _items.fold(0, (total, item) => total + item.quantity);
  }

  // 1. RENAME 'totalPrice' to 'subtotal'
  //    This is the total price *before* tax.
  double get subtotal {
    double total = 0.0;
    for (var item in _items) {
      total += (item.price * item.quantity);
    }
    return total;
  }

  // 2. ADD this new getter for VAT (12%)
  double get vat {
    return subtotal * 0.12; // 12% of the subtotal
  }

  // 3. ADD this new getter for the FINAL total
  double get totalPriceWithVat {
    return subtotal + vat;
  }

  // 7. Constructor - Empty constructor to avoid deadlock
  CartProvider() {
    debugPrint('CartProvider created.');
  }

  // 3. ADD this new PUBLIC method. We moved all the logic here.
  void initializeAuthListener() {
    debugPrint('CartProvider auth listener initialized');

    // Check if user is already logged in (for app startup)
    final User? currentUser = _auth.currentUser;
    if (currentUser != null) {
      debugPrint(
          'User already logged in: ${currentUser.uid}. Fetching cart...');
      _userId = currentUser.uid;
      _fetchCart(); // Load their cart from Firestore
    }

    // Listen to authentication changes
    _authSubscription = _auth.authStateChanges().listen((User? user) {
      if (user == null) {
        // User is logged out
        debugPrint('User logged out, clearing cart.');
        _userId = null;
        _items = []; // Clear local cart
        notifyListeners(); // Update UI immediately
      } else {
        // User is logged in (or logged in again)
        if (_userId != user.uid) {
          // Only fetch if it's a different user or first time
          debugPrint('User logged in: ${user.uid}. Fetching cart...');
          _userId = user.uid;
          _fetchCart(); // Load their cart from Firestore
        }
      }
    });
  }

  // 8. Fetches the cart from Firestore
  Future<void> _fetchCart() async {
    if (_userId == null) return; // Not logged in, nothing to fetch
    try {
      // 1. Get the user's specific cart document
      final doc = await _firestore.collection('userCarts').doc(_userId).get();

      if (doc.exists && doc.data()!['cartItems'] != null) {
        // 2. Get the list of items from the document
        final List<dynamic> cartData =
            doc.data()!['cartItems'] as List<dynamic>;

        // 3. Convert that list of Maps into our List<CartItem>
        //    (This is why we made CartItem.fromJson!)
        _items = cartData
            .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
            .toList();
        debugPrint('Cart fetched successfully: ${_items.length} items');
      } else {
        // 4. The user has no saved cart, start with an empty one
        _items = [];
      }
    } catch (e) {
      debugPrint('Error fetching cart: $e');
      _items = []; // On error, default to an empty cart
    }
    notifyListeners(); // Update the UI
  }

  // 9. Saves the current local cart to Firestore
  Future<void> _saveCart() async {
    if (_userId == null) return; // Not logged in, nowhere to save
    try {
      // 1. Convert our List<CartItem> into a List<Map>
      //    (This is why we made toJson()!)
      final List<Map<String, dynamic>> cartData =
          _items.map((item) => item.toJson()).toList();

      // 2. Find the user's document and set the 'cartItems' field
      await _firestore.collection('userCarts').doc(_userId).set({
        'cartItems': cartData,
      });
      debugPrint('Cart saved to Firestore');
    } catch (e) {
      debugPrint('Error saving cart: $e');
    }
  }

  void addItem(String id, String name, double price, int quantity) {
    // 3. Check if the item is already in the cart
    var index = _items.indexWhere((item) => item.id == id);
    if (index != -1) {
      // 4. If YES: Add the new quantity to the existing quantity
      _items[index].quantity += quantity;
    } else {
      // 5. If NO: Add the item with the specified quantity
      _items.add(CartItem(
        id: id,
        name: name,
        price: price,
        quantity: quantity, // Use the quantity from the parameter
      ));
    }
    _saveCart(); // This is the same
    notifyListeners(); // This is the same
  }

  void removeItem(String id) {
    _items.removeWhere((CartItem item) => item.id == id);
    _saveCart(); // 11. Save to Firestore
    notifyListeners();
  }

  // 1. Creates an order in the 'orders' collection
  Future<void> placeOrder() async {
    // 2. Check if we have a user and items
    if (_userId == null || _items.isEmpty) {
      // Don't place an order if cart is empty or user is logged out
      throw Exception('Cart is empty or user is not logged in.');
    }
    try {
      // 3. Convert our List<CartItem> to a List<Map> using toJson()
      final List<Map<String, dynamic>> cartData =
          _items.map((item) => item.toJson()).toList();

      // 1. --- THIS IS THE CHANGE ---
      //    Get all our new calculated values
      final double sub = subtotal;
      final double v = vat;
      final double total = totalPriceWithVat;
      final int count = itemCount;

      // 2. Update the data we save to Firestore
      await _firestore.collection('orders').add({
        'userId': _userId,
        'items': cartData, // Our list of item maps
        'subtotal': sub, // 3. ADD THIS
        'vat': v, // 4. ADD THIS
        'totalPrice': total, // 5. This is now the VAT-inclusive price
        'itemCount': count,
        'status': 'Pending', // 6. IMPORTANT: For admin verification
        'createdAt': FieldValue.serverTimestamp(), // For sorting
      });
      // --- END OF CHANGE ---

      // 7. Note: We DO NOT clear the cart here.
      //    We'll call clearCart() separately from the UI after this succeeds.
    } catch (e) {
      debugPrint('Error placing order: $e');
      // 8. Re-throw the error so the UI can catch it
      rethrow;
    }
  }

  // 9. Clears the cart locally AND in Firestore
  Future<void> clearCart() async {
    // 10. Clear the local list
    _items = [];

    // 11. If logged in, clear the Firestore cart as well
    if (_userId != null) {
      try {
        // 12. Set the 'cartItems' field in their cart doc to an empty list
        await _firestore.collection('userCarts').doc(_userId).set({
          'cartItems': <Map<String, dynamic>>[],
        });
        debugPrint('Firestore cart cleared.');
      } catch (e) {
        debugPrint('Error clearing Firestore cart: $e');
      }
    }

    // 13. Notify all listeners (this will clear the UI)
    notifyListeners();
  }

  // 12. Dispose method
  @override
  void dispose() {
    _authSubscription?.cancel(); // Cancel the auth listener
    super.dispose();
  }
}
