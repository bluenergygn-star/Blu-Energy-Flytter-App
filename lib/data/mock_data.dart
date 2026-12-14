import '../core/i18n.dart';
import 'models.dart';

/// Données de démonstration, reprises des maquettes 2026.
/// Elles seront remplacées par les réponses de l'API du back-office.
class MockData {
  static const depots = <Depot>[
    Depot(
        id: 'kipe',
        latitude: 9.6412, longitude:  -13.6290,
        name: 'Dépôt Kipé',
        isRelay: false,
        address: 'Kipé, près du rond-point',
        distanceKm: 1.2,
        stock6: 24,
        stock12: 40,
        opensMin: 420,
        closesMin: 1200,
        mapX: .22,
        mapY: .30),
    Depot(
        id: 'taouyah',
        latitude: 9.6250, longitude:  -13.6420,
        name: 'Relais Taouyah',
        isRelay: true,
        address: 'Taouyah, après la mosquée',
        distanceKm: 2.4,
        stock6: 12,
        stock12: 4,
        opensMin: 420,
        closesMin: 1260,
        mapX: .70,
        mapY: .22),
    Depot(
        id: 'kaloum',
        latitude: 9.5092, longitude:  -13.7122,
        name: 'Dépôt Kaloum',
        isRelay: false,
        address: 'Rue KA-020, face à la station',
        distanceKm: 4.1,
        stock6: 30,
        stock12: 52,
        opensMin: 420,
        closesMin: 1140,
        mapX: .30,
        mapY: .72),
    Depot(
        id: 'lambanyi',
        latitude: 9.6630, longitude:  -13.6040,
        name: 'Relais Lambanyi',
        isRelay: true,
        address: 'Lambanyi, carrefour',
        distanceKm: 4.6,
        stock6: 0,
        stock12: 18,
        opensMin: 420,
        closesMin: 1200,
        mapX: .62,
        mapY: .62),
    Depot(
        id: 'matoto',
        latitude: 9.6060, longitude:  -13.6040,
        name: 'Dépôt Matoto',
        isRelay: false,
        address: 'Matoto marché',
        distanceKm: 5.8,
        stock6: 41,
        stock12: 63,
        opensMin: 420,
        closesMin: 1200,
        mapX: .85,
        mapY: .45),
    Depot(
        id: 'nongo',
        latitude: 9.6780, longitude:  -13.6230,
        name: 'Relais Nongo',
        isRelay: true,
        address: 'Nongo, école primaire',
        distanceKm: 6.3,
        stock6: 8,
        stock12: 15,
        opensMin: 420,
        closesMin: 1260,
        forceClosed: true,
        mapX: .12,
        mapY: .52),
  ];

  /// Recharges déjà faites par la cliente de démonstration (historique des recharges).
  static List<GasOrder> pastRefills() {
    final now = DateTime.now();
    GasOrder r(String ref, int daysAgo, PaymentMethod pay, String bottle, double kg, String driver) => GasOrder(
          ref: ref,
          format: BottleFormat.kg12,
          address: 'Kipé · domicile',
          landmark: 'Près de la pharmacie Aïcha, portail vert',
          slot: '14h – 16h',
          payment: pay,
          createdAt: now.subtract(Duration(days: daysAgo)),
          status: OrderStatus.closed,
          sync: SyncStatus.synced,
          driverName: driver,
          bottleCode: bottle,
          weighed: kg,
          scannedBottle: bottle,
        );
    return [
      r('BLU-0371', 61, PaymentMethod.orangeMoney, 'BLU-12K-004311', 12.4, 'Sekou Touré'),
      r('BLU-0388', 34, PaymentMethod.cash, 'BLU-12K-004311', 12.5, 'Mamadou Diallo'),
      r('BLU-0402', 8, PaymentMethod.momo, 'BLU-12K-004587', 12.5, 'Mamadou Diallo'),
    ];
  }

  static const addresses = [
    SavedAddress(label: 'Kipé · domicile', landmark: 'Près de la pharmacie Aïcha, portail vert'),
    SavedAddress(label: 'Taouyah · sœur', landmark: 'Après la mosquée, portail bleu'),
  ];

  static const myBottle = Bottle(
    serial: 'BLU-12K-004587',
    format: BottleFormat.kg12,
    requalified: '03/2024',
    nextRequalification: '03/2034',
    lastWeight: 12.5,
    lastWeightDate: '2 nov.',
    history: [
      'Livrée chez vous · 12,5 kg|2 nov.',
      'Remplissage|31 oct.',
      'Contrôle dépôt|30 oct.',
    ],
  );

  static List<Course> courses() => [
        Course(
          ref: 'BLU-0412',
          clientName: 'Aïssatou Bah',
          clientSince: '8 mois',
          clientOrders: 11,
          area: 'Kipé',
          landmark: 'Près de la pharmacie Aïcha · portail vert, deuxième maison à droite',
          note: 'Merci d\'appeler en arrivant, la sonnette ne marche pas.',
          format: BottleFormat.kg12,
          slot: '14h – 16h',
          payment: PaymentMethod.orangeMoney,
          status: 'ready',
        ),
        Course(
          ref: 'BLU-0415',
          clientName: 'Ibrahima Sow',
          clientSince: '3 mois',
          clientOrders: 4,
          area: 'Ratoma',
          landmark: 'Derrière la boulangerie, portail noir',
          note: '',
          format: BottleFormat.kg6,
          slot: '14h – 16h',
          payment: PaymentMethod.cash,
          status: 'toPrepare',
        ),
        Course(
          ref: 'BLU-0419',
          clientName: 'Restaurant Le Damier',
          clientSince: '1 an',
          clientOrders: 52,
          area: 'Kaloum',
          landmark: 'Rue KA-014, entrée de service',
          note: 'Livrer par l\'arrière, 3 bouteilles.',
          format: BottleFormat.kg12,
          slot: '16h – 18h',
          payment: PaymentMethod.momo,
          status: 'toPrepare',
        ),
        Course(
          ref: 'BLU-0421',
          clientName: 'Mariama Sylla',
          clientSince: '5 mois',
          clientOrders: 6,
          area: 'Matoto',
          landmark: 'Marché de Matoto, boutique de tissus',
          note: 'Son ancien détendeur fuit : reprendre la pièce usée.',
          format: BottleFormat.kg12,
          slot: '16h – 18h',
          payment: PaymentMethod.cash,
          status: 'ready',
          type: const OrderType(item: OrderItem.equipment, itemCode: 'detendeur', itemName: 'Détendeur'),
        ),
      ];

  /// Point de vente du vendeur de démonstration.
  static SiteStock vendorStock() => SiteStock(
        full6: 12,
        full12: 4,
        empty6: 9,
        empty12: 16,
        capacity6: 25,
        capacity12: 28,
        threshold6: 5,
        threshold12: 6,
        fullSerials: {
          for (var i = 0; i < 12; i++) 'BLU-06K-0013${(70 + i).toString()}',
          'BLU-12K-004812',
          'BLU-12K-004790',
          'BLU-12K-004655',
          'BLU-12K-004700',
        },
      );

  static List<Equipment> vendorEquipment() => [
        Equipment(
            id: 'balance',
            name: 'Balance de pesée',
            detail: 'étalonnée le 10/10/2026',
            kind: EquipmentKind.fixed,
            quantity: 1,
            threshold: 1,
            ok: true,
            icon: 'scale'),
        Equipment(
            id: 'extincteur',
            name: 'Extincteur',
            detail: 'contrôle avant 01/2027',
            kind: EquipmentKind.fixed,
            quantity: 1,
            threshold: 1,
            ok: true,
            icon: 'shield'),
        Equipment(
            id: 'presentoir',
            name: 'Présentoir et cage',
            detail: 'cadenas posé',
            kind: EquipmentKind.fixed,
            quantity: 1,
            threshold: 1,
            ok: true,
            icon: 'store'),
        Equipment(
            id: 'detendeur',
            name: 'Détendeurs',
            detail: 'seuil : 4',
            kind: EquipmentKind.accessory,
            quantity: 8,
            threshold: 4,
            ok: true,
            icon: 'build'),
        Equipment(
            id: 'tuyau',
            name: 'Tuyaux 1,5 m',
            detail: 'seuil : 5',
            kind: EquipmentKind.accessory,
            quantity: 3,
            threshold: 5,
            ok: true,
            icon: 'tag'),
        Equipment(
            id: 'joint',
            name: 'Joints',
            detail: 'paquet de 10 · seuil : 20',
            kind: EquipmentKind.accessory,
            quantity: 40,
            threshold: 20,
            ok: true,
            icon: 'tag'),
      ];

  static Restock vendorRestock() => Restock(
        ref: 'R-0187',
        from: 'Dépôt Kipé',
        driver: 'Alpha Bangoura · tricycle 21',
        format: BottleFormat.kg12,
        expected: [
          for (var i = 0; i < 20; i++)
            'BLU-12K-0049${(i + 1).toString().padLeft(2, '0')}',
        ],
      );

  static List<Sale> vendorSalesSeed(String siteId, String phone) {
    final now = DateTime.now();
    DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
    return [
      Sale(
          id: 'seed-1',
          bottleCode: 'BLU-12K-004601',
          format: BottleFormat.kg12,
          type: SaleType.exchange,
          payment: PaymentMethod.momo,
          amount: 143500,
          siteId: siteId,
          vendorPhone: phone,
          customerPhone: '628440102',
          customerName: 'Fatoumata Barry',
          scannedAt: at(9, 12),
          syncedAt: at(9, 12),
          sync: SyncStatus.synced),
      Sale(
          id: 'seed-2',
          bottleCode: 'BLU-06K-001302',
          format: BottleFormat.kg6,
          type: SaleType.exchange,
          payment: PaymentMethod.cash,
          amount: 72000,
          siteId: siteId,
          vendorPhone: phone,
          customerPhone: '664120355',
          customerName: 'Moussa Camara',
          scannedAt: at(10, 58),
          syncedAt: at(10, 58),
          sync: SyncStatus.synced),
    ];
  }

  /// Achats au point de vente et livraison de matériel (démonstration) : ils s'ajoutent
  /// aux commandes de [siteOrders] pour montrer les quatre types de commande au vendeur.
  static List<SiteOrder> typedSiteOrders() {
    final now = DateTime.now();
    DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
    return [
      SiteOrder(
          ref: 'BLU-0423',
          clientName: 'Fatou Kaba',
          clientPhone: '621300455',
          format: BottleFormat.kg12,
          area: 'Taouyah',
          landmark: 'Au point de vente',
          slot: '16h – 18h',
          payment: PaymentMethod.cash,
          createdAt: ago(35),
          type: const OrderType(mode: OrderMode.purchase)),
      SiteOrder(
          ref: 'BLU-0424',
          clientName: 'Boubacar Diallo',
          clientPhone: '664778120',
          format: BottleFormat.kg12,
          area: 'Taouyah',
          landmark: 'Au point de vente',
          slot: 'Au plus tôt',
          payment: PaymentMethod.cash,
          createdAt: ago(50),
          status: OrderStatus.prepared,
          type: const OrderType(
              item: OrderItem.equipment,
              mode: OrderMode.purchase,
              itemCode: 'tuyau',
              itemName: 'Tuyau 1,5 m',
              qty: 2)),
      SiteOrder(
          ref: 'BLU-0421',
          clientName: 'Mariama Sylla',
          clientPhone: '622118090',
          format: BottleFormat.kg12,
          area: 'Matoto',
          landmark: 'Marché de Matoto, boutique de tissus',
          slot: '16h – 18h',
          payment: PaymentMethod.cash,
          createdAt: ago(75),
          status: OrderStatus.assigned,
          driverName: 'Mamadou Diallo',
          type: const OrderType(item: OrderItem.equipment, itemCode: 'detendeur', itemName: 'Détendeur')),
    ];
  }

  /// Commandes de clients rattachées au site du vendeur (démonstration).
  static List<SiteOrder> siteOrders() {
    final now = DateTime.now();
    DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
    return [
      SiteOrder(
          ref: 'BLU-0412',
          clientName: 'Aïssatou Bah',
          clientPhone: '622450000',
          format: BottleFormat.kg12,
          area: 'Kipé',
          landmark: 'Près de la pharmacie Aïcha, portail vert',
          slot: '14h – 16h',
          payment: PaymentMethod.orangeMoney,
          createdAt: ago(95),
          status: OrderStatus.onTheWay,
          driverName: 'Mamadou Diallo',
          bottleCode: 'BLU-12K-004812'),
      SiteOrder(
          ref: 'BLU-0415',
          clientName: 'Ibrahima Sow',
          clientPhone: '664300118',
          format: BottleFormat.kg6,
          area: 'Ratoma',
          landmark: 'Derrière la boulangerie, portail noir',
          slot: '14h – 16h',
          payment: PaymentMethod.cash,
          createdAt: ago(60),
          status: OrderStatus.assigned,
          driverName: 'Mamadou Diallo'),
      SiteOrder(
          ref: 'BLU-0419',
          clientName: 'Restaurant Le Damier',
          clientPhone: '655908877',
          format: BottleFormat.kg12,
          area: 'Kaloum',
          landmark: 'Rue KA-014, entrée de service',
          slot: '16h – 18h',
          payment: PaymentMethod.momo,
          createdAt: ago(20)),
      SiteOrder(
          ref: 'BLU-0398',
          clientName: 'Fatoumata Barry',
          clientPhone: '628440102',
          format: BottleFormat.kg12,
          area: 'Taouyah',
          landmark: 'Après la mosquée, maison bleue',
          slot: '10h – 12h',
          payment: PaymentMethod.momo,
          createdAt: ago(60 * 26),
          status: OrderStatus.closed,
          driverName: 'Alpha Condé',
          bottleCode: 'BLU-12K-004655',
          weighed: 12.5,
          deliveredAt: ago(60 * 24)),
      SiteOrder(
          ref: 'BLU-0391',
          clientName: 'Moussa Camara',
          clientPhone: '664120355',
          format: BottleFormat.kg6,
          area: 'Lambanyi',
          landmark: 'Carrefour, boutique Le Soleil',
          slot: '18h – 20h',
          payment: PaymentMethod.cash,
          createdAt: ago(60 * 50),
          status: OrderStatus.cancelled),
    ];
  }

  static List<ChatMessage> get supportChat => [
    ChatMessage(tr('Bonjour Aïssatou. Que souhaitez-vous ?', 'Hello Aïssatou. How can we help?'), mine: false, time: '13:55'),
    ChatMessage(
        tr('Bonjour, je voudrais livrer ma prochaine commande chez ma sœur à Taouyah.', 'Hello, I would like my next order delivered to my sister’s in Taouyah.'),
        mine: true,
        time: '13:56'),
    ChatMessage(
        tr('C\'est noté. Quel est le repère ? Le livreur enregistrera le point GPS sur place.', 'Noted. What is the landmark? The driver will record the GPS point on site.'),
        mine: false,
        time: '13:57',
        author: tr('Fatou, conseillère', 'Fatou, adviser')),
    ChatMessage(tr('Après la mosquée de Taouyah, portail bleu.', 'After the Taouyah mosque, blue gate.'), mine: true, time: '13:58'),
  ];

  static List<ChatMessage> get driverChat => [
    ChatMessage(
        tr('Bonjour, je suis à la pharmacie Aïcha. Le portail vert, c\'est à gauche ou à droite ?', 'Hello, I am at the Aïcha pharmacy. Is the green gate on the left or the right?'),
        mine: false,
        time: '14:21'),
    ChatMessage(tr('À droite, deuxième maison. J\'arrive au portail.', 'On the right, second house. I am coming to the gate.'), mine: true, time: '14:22'),
    ChatMessage(tr('D\'accord, je prépare la balance pour la pesée.', 'OK, I am getting the scale ready for the weighing.'), mine: false, time: '14:22'),
  ];
}
