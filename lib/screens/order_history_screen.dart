import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:ecommerce_app/widgets/order_card.dart'; // 1. Import our new card

class OrderHistoryScreen extends StatelessWidget {
  const OrderHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // 2. Get the current user
    final User? user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Orders'),
      ),
      // 3. Check if the user is logged in
      body: user == null
          ? const Center(
              child: Text('Please log in to see your orders.'),
            )
          // 4. If logged in, show the StreamBuilder
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              // 5. Proper Firestore query: Filter by userId and order by createdAt
              //    This requires a composite index (see firestore.indexes.json or follow the error URL)
              stream: FirebaseFirestore.instance
                  .collection('orders')
                  .where('userId', isEqualTo: user.uid)
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot) {
                // 8. Handle loading state
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                // 9. Handle error state
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.red),
                        const SizedBox(height: 16),
                        Text('Error: ${snapshot.error}'),
                        const SizedBox(height: 16),
                        const Text(
                          'If you see an index error, please create the required index in Firebase Console.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  );
                }

                // 10. Handle no data (no orders)
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Text('You have not placed any orders yet.'),
                  );
                }

                // 11. Get the filtered orders (already filtered by Firestore query)
                final orderDocs = snapshot.data!.docs;

                // 12. Use ListView.builder to show the list
                return ListView.builder(
                  itemCount: orderDocs.length,
                  itemBuilder: (BuildContext context, int index) {
                    // 13. Get the data for a single order
                    final orderData = orderDocs[index].data();

                    // 14. Return our custom OrderCard widget
                    return OrderCard(orderData: orderData);
                  },
                );
              },
            ),
    );
  }
}

