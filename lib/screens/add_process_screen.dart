import 'package:flutter/material.dart';

import '../data/scheduler.dart';
import '../models/process_model.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_button.dart';
import '../widgets/top_bar.dart';

class AddProcessScreen extends StatefulWidget {
  final ValueChanged<ProcessModel> onSave;
  final VoidCallback onBack;
  final VoidCallback onToggleTheme;
  final bool isDark;

  const AddProcessScreen({
    super.key,
    required this.onSave,
    required this.onBack,
    required this.onToggleTheme,
    required this.isDark,
  });

  @override
  State<AddProcessScreen> createState() => _AddProcessScreenState();
}

class _AddProcessScreenState extends State<AddProcessScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _arrival = TextEditingController(text: '0');
  final _burst = TextEditingController(text: '5');
  final _priority = TextEditingController(text: '1');

  @override
  void dispose() {
    _name.dispose();
    _arrival.dispose();
    _burst.dispose();
    _priority.dispose();
    super.dispose();
  }

  String? _numberValidator(
    String? value, {
    bool allowZero = false,
    int max = Scheduler.maxInputValue,
  }) {
    final number = int.tryParse(value ?? '');
    final min = allowZero ? 0 : 1;
    if (number == null || number < min || number > max) {
      return 'Enter $min–$max';
    }
    return null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    widget.onSave(
      ProcessModel(
        id: '',
        name: _name.text.trim(),
        arrivalTime: int.parse(_arrival.text),
        burstTime: int.parse(_burst.text),
        priority: int.parse(_priority.text),
        status: ProcessStatus.ready,
      ),
    );

    _name.clear();
    _arrival.text = '0';
    _burst.text = '5';
    _priority.text = '1';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TopBar(
                  title: 'Add Process',
                  subtitle: 'Create a process for your scheduling queue',
                  icon: Icons.add_task_rounded,
                  actions: [
                    IconButton.filledTonal(
                      tooltip: widget.isDark
                          ? 'Use light theme'
                          : 'Use dark theme',
                      onPressed: widget.onToggleTheme,
                      icon: Icon(
                        widget.isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Back to processes'),
                ),
                const SizedBox(height: 8),
                GlassCard(
                  padding: const EdgeInsets.all(22),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Process details',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Set the arrival time, CPU burst, and scheduling priority.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _Field(
                          controller: _name,
                          label: 'Process name',
                          hint: 'e.g. Web Browser',
                          icon: Icons.label_outline_rounded,
                          keyboardType: TextInputType.text,
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter a process name'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 700;
                            final fields = [
                              _Field(
                                controller: _arrival,
                                label: 'Arrival time',
                                hint: '0',
                                icon: Icons.login_rounded,
                                suffix: 'ms',
                                validator: (value) =>
                                    _numberValidator(value, allowZero: true),
                              ),
                              _Field(
                                controller: _burst,
                                label: 'Burst time',
                                hint: '5',
                                icon: Icons.timer_outlined,
                                suffix: 'ms',
                                validator: (value) => _numberValidator(
                                  value,
                                  max: Scheduler.maxTotalBurst,
                                ),
                              ),
                              _Field(
                                controller: _priority,
                                label: 'Priority',
                                hint: '1',
                                icon: Icons.flag_outlined,
                                helper: '1 = highest',
                                validator: (value) => _numberValidator(value),
                              ),
                            ];

                            if (!wide) {
                              return Column(
                                children: [
                                  fields[0],
                                  const SizedBox(height: 16),
                                  fields[1],
                                  const SizedBox(height: 16),
                                  fields[2],
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: fields[0]),
                                const SizedBox(width: 12),
                                Expanded(child: fields[1]),
                                const SizedBox(width: 12),
                                Expanded(child: fields[2]),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppTheme.primary.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                color: AppTheme.primary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Arrival time determines when the process enters the ready queue. Burst time is the CPU time it needs to finish.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth >= 520
                                ? 220.0
                                : constraints.maxWidth;
                            return Align(
                              alignment: Alignment.centerRight,
                              child: SizedBox(
                                width: width,
                                child: GradientButton(
                                  text: 'Add Process',
                                  icon: Icons.add_rounded,
                                  onPressed: _save,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final String? suffix;
  final String? helper;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;

  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.suffix,
    this.helper,
    this.keyboardType = TextInputType.number,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        if (helper != null) ...[
          const SizedBox(height: 2),
          Text(
            helper!,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon),
            suffixText: suffix,
          ),
          validator: validator,
        ),
      ],
    );
  }
}
