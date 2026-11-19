import 'package:flutter/material.dart';

void main() => runApp(const CommercialApp());

class CommercialApp extends StatelessWidget {
  const CommercialApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WA-AKG Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F9D78)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F8F7),
      ),
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  final pages = const [HomePage(), InboxPage(), LeadsPage(), ConnectionsPage()];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: pages[index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.insights_outlined), label: 'Início'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), label: 'Inbox'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Leads'),
          NavigationDestination(icon: Icon(Icons.link_outlined), label: 'Conexões'),
        ],
      ),
    );
  }
}

class PageFrame extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  const PageFrame({required this.title, required this.subtitle, required this.child, super.key});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(subtitle, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.black54)),
          const SizedBox(height: 20),
          child,
        ],
      );
}

class MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const MetricCard({required this.label, required this.value, required this.icon, super.key});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(icon)),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), Text(label)]),
          ]),
        ),
      );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context) => PageFrame(
        title: 'Bom dia, sua próxima venda começa aqui',
        subtitle: 'Veja as oportunidades que precisam de atenção hoje.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Card(color: Theme.of(context).colorScheme.primaryContainer, child: const ListTile(leading: Icon(Icons.check_circle_outline), title: Text('WhatsApp conectado'), subtitle: Text('Sua equipe está pronta para atender.'))),
          const SizedBox(height: 12),
          const MetricCard(label: 'Conversas sem resposta', value: '12', icon: Icons.mark_email_unread_outlined),
          const MetricCard(label: 'Follow-ups para hoje', value: '7', icon: Icons.schedule_outlined),
          const MetricCard(label: 'Leads novos', value: '24', icon: Icons.person_add_alt_1_outlined),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.arrow_forward), label: const Text('Ver próximas oportunidades')),
        ]),
      );
}

class InboxPage extends StatelessWidget {
  const InboxPage({super.key});
  @override
  Widget build(BuildContext context) {
    final names = ['Mariana Souza', 'Clínica Vida', 'João Ferreira', 'Loja Central'];
    return PageFrame(
      title: 'Caixa de entrada',
      subtitle: 'Responda clientes e avance oportunidades.',
      child: Column(children: [
        for (final name in names)
          Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.person_outline)), title: Text(name), subtitle: const Text('Preciso de um orçamento para amanhã'), trailing: const Icon(Icons.chevron_right))),
      ]),
    );
  }
}

class LeadsPage extends StatelessWidget {
  const LeadsPage({super.key});
  @override
  Widget build(BuildContext context) => PageFrame(title: 'Leads e oportunidades', subtitle: 'Acompanhe cada conversa até o fechamento.', child: Column(children: ['Novos', 'Em atendimento', 'Aguardando resposta', 'Ganhos'].map((stage) => Card(child: ListTile(title: Text(stage), trailing: const Chip(label: Text('0'))))).toList()));
}

class ConnectionsPage extends StatelessWidget {
  const ConnectionsPage({super.key});
  @override
  Widget build(BuildContext context) => PageFrame(title: 'Conexões', subtitle: 'Gerencie os números autorizados para sua equipe.', child: Card(child: ListTile(leading: const Icon(Icons.check_circle, color: Colors.green), title: const Text('WhatsApp principal'), subtitle: const Text('Conectado'), trailing: IconButton(onPressed: () {}, icon: const Icon(Icons.chevron_right)))));
}
