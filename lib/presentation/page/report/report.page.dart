import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sedae_budget/entity/entity.dart';
import 'package:sedae_budget/presentation/page/compare/peer_stats.view_model.dart';
import 'package:sedae_budget/presentation/page/report/widget/generation_avg_chart.dart';
import 'package:sedae_budget/presentation/page/report/widget/monthly_insight_card.dart';
import 'package:sedae_budget/presentation/presentation.dart';
import 'package:sedae_budget/theme/theme.dart';

class ReportPage extends ConsumerWidget {
  const ReportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(monthOverviewProvider);
    final selfTrend = ref.watch(selfTrendProvider);
    final generationAvg = ref.watch(generationAvgProvider);
    final month = ref.watch(selectedMonthProvider);

    return DefaultLayout(
      child: overview.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => LoadErrorView(error: e),
        data: (o) {
          // 리포트는 또래 비교가 중심이라, 또래 통계를 못 읽으면 화면 전체를 안내로 바꾼다.
          final peer = o.peer;
          if (peer == null) return const LoadErrorView.peer();
          // '내 세대' 강조는 순위·인사이트를 계산한 또래 통계의 나이대를 따른다.
          final ageGroup = peer.ageGroup;
          // 빈 달이거나 표본이 없으면 순위가 없다.
          final rank = switch (o.standing) {
            PeerCompared(:final rank) => rank,
            _ => null,
          };
          // 소득이 없으면 저축률·소득 대비 지출 모두 '—'.
          final savingsRate = o.month.savingsRate;
          final incomeRatio = o.month.expenseRatio;
          final insight = o.largestGap;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              // ── 헤더 ─────────────────────────────────────────────
              Text(
                _eyebrow(month, ref.read(selectedMonthProvider.notifier).today),
                style: context.typo.caption1W600.copyWith(
                  color: context.color.label.assistive,
                ),
              ),
              Text(
                month.fullName,
                style: context.typo.pageTitle.copyWith(
                  color: context.color.label.normal,
                ),
              ),
              const SizedBox(height: 14),

              // ── 이달의 발견 ──────────────────────────────────────
              MonthlyInsightCard(
                body: _insightBody(context, insight),
                sub: insight?.comparison.insightSub,
              ),

              const SizedBox(height: 13),

              // ── 3 stat tiles ─────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      label: rankSideLabel,
                      value: rank?.topPercentText ?? '—',
                      accent: true,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _StatTile(
                      label: '저축률',
                      value: savingsRate == null ? '—' : '$savingsRate%',
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _StatTile(
                      label: '소득 대비 지출',
                      value: incomeRatio == null ? '—' : '$incomeRatio%',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // ── 세대별 월평균 ──────────────────────────────────────
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '세대별 월평균 지출',
                      style: context.typo.sectionTitle.copyWith(
                        fontSize: 13,
                        color: context.color.label.normal,
                      ),
                    ),
                    const SizedBox(height: 14),
                    generationAvg.when(
                      loading: () => const SizedBox(height: 84),
                      error: (e, _) => LoadErrorView(error: e),
                      data: (avgs) => GenerationAvgChart(
                        myGroup: ageGroup,
                        avgByGroup: avgs,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // ── 세대별 대표 소비 ───────────────────────────────────
              Text(
                '세대별 대표 소비',
                style: context.typo.caption1W600.copyWith(
                  fontWeight: context.typo.bold,
                  color: context.color.label.normal,
                ),
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final g in AgeGroup.values)
                    DesignChip(
                      label: '${g.label} · ${g.signatureSpend}',
                      style: g == ageGroup
                          ? DesignChipStyle.coral
                          : DesignChipStyle.outline,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              // ── 자기 추이 ─────────────────────────────────────────
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '최근 6개월 내 지출',
                      style: context.typo.sectionTitle.copyWith(
                        fontSize: 13,
                        color: context.color.label.normal,
                      ),
                    ),
                    const SizedBox(height: 14),
                    selfTrend.when(
                      loading: () => const SizedBox(
                        height: 96,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => LoadErrorView(error: e),
                      data: (trend) => _SelfTrendBars(trend: trend),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 헤더 윗줄. 이번 달은 아직 진행 중이라 오늘까지의 값임을 밝힌다('월간 리포트 · 27일 기준').
  String _eyebrow(YearMonth month, DateTime today) =>
      month.isCurrent(today) ? '월간 리포트 · ${today.day}일 기준' : '월간 리포트';

  /// "이달의 발견" 본문: [PeerText.insightLine]의 앞말·분류(강조)·뒷말을 잇는다.
  InlineSpan _insightBody(
    BuildContext context,
    ({BudgetCategory category, PeerComparison comparison})? i,
  ) {
    if (i == null) return const TextSpan(text: noInsightText);
    final (:prefix, :highlight, :suffix) = i.comparison.insightLine(i.category);
    return TextSpan(
      children: [
        TextSpan(text: prefix),
        TextSpan(
          text: highlight,
          style: MonthlyInsightCard.highlightStyle(context),
        ),
        TextSpan(text: suffix),
      ],
    );
  }
}

/// 디자인 stat 타일: 값 800·19(첫 타일 코랄) + 라벨 500·10, r16 + border.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.accent = false,
  });

  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: context.typo.amountDisplaySmall.copyWith(
                fontSize: 19,
                letterSpacing: -0.3,
                color: accent
                    ? context.color.primary.normal
                    : context.color.label.normal,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: context.typo.caption2W500.copyWith(
              color: context.color.label.assistive,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelfTrendBars extends StatelessWidget {
  const _SelfTrendBars({required this.trend});

  final List<MonthExpense> trend;

  @override
  Widget build(BuildContext context) {
    final maxExpense = trend.fold<int>(
      1,
      (m, e) => e.expense > m ? e.expense : m,
    );

    return SizedBox(
      height: 96,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: trend.map((e) {
          final h = 4.0 + 74.0 * e.expense / maxExpense;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: h,
                    decoration: BoxDecoration(
                      color: context.color.line.neutral,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    e.month.shortName,
                    style: context.typo.caption2W600.copyWith(
                      color: context.color.label.assistive,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
