import 'package:flutter/material.dart';
import 'package:mmobile/Objects/movie.dart';
import 'package:mmobile/Objects/movies_list.dart';
import 'package:mmobile/Widgets/Shared/md3_ui.dart';
import 'package:mmobile/Widgets/Shared/movie_status_control.dart';

class MovieRateButtons extends StatelessWidget {
  final bool? showTitle;
  final bool? addMargin;
  final bool? fromSearch;
  final bool closeParentOnRate;
  final Movie movie;
  final bool shouldRequestReview;
  final MoviesList? moviesList;

  const MovieRateButtons({
    super.key,
    this.showTitle,
    this.addMargin,
    this.fromSearch = false,
    this.closeParentOnRate = true,
    required this.movie,
    this.shouldRequestReview = false,
    this.moviesList,
  });

  @override
  Widget build(BuildContext context) {
    final isTitledSheet = showTitle != null && showTitle!;
    final content = MovieStatusSelector(
      movie: movie,
      shouldRequestReview: shouldRequestReview,
      closeParentOnRate: closeParentOnRate || fromSearch == true,
      showHeading: false,
      adaptiveColumns: false,
      tileHeight: 80,
      sourceSurface: fromSearch == true ? 'search' : 'movie_actions',
    );

    if (!isTitledSheet) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: content,
      );
    }

    return Md3BottomSheetSurface(child: content);
  }
}
