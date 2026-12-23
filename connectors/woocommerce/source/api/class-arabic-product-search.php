<?php
/**
 * Spelling-tolerant Arabic product titles in opt-in mobile Store API reads.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

final class MobiShop_Arabic_Product_Search {
	/** Fold both sides of the comparison. Never change titles or the user's input. */
	private const FOLD = array(
		'أ' => 'ا', 'إ' => 'ا', 'آ' => 'ا', 'ٱ' => 'ا',
		'ى' => 'ي', 'ی' => 'ي', 'ة' => 'ه', 'ک' => 'ك',
		'ـ' => '', 'ً' => '', 'ٌ' => '', 'ٍ' => '', 'َ' => '', 'ُ' => '',
		'ِ' => '', 'ّ' => '', 'ْ' => '', 'ٓ' => '', 'ٔ' => '', 'ٕ' => '', 'ٰ' => '',
	);

	/** Nested REST calls must not inherit the outer request's search. */
	private array $terms = array();

	public function register(): void {
		add_filter( 'rest_request_before_callbacks', array( $this, 'begin' ), 10, 3 );
		add_filter( 'rest_request_after_callbacks', array( $this, 'end' ), 100 );
		add_filter( 'posts_clauses', array( $this, 'match_title' ), 20, 2 );
	}

	public function begin( $response, $handler, $request ) {
		$term = $request->get_param( 'search' );
		$active = ! is_wp_error( $response )
			&& 'GET' === $request->get_method()
			&& '1' === $request->get_param( 'mobishop_arabic_search' )
			&& 'mobile' === $request->get_header( 'X-MobiShop-Channel' )
			&& preg_match( '#^/wc/store/(?:v1/)?products(?:/collection-data)?/?$#D', $request->get_route() )
			&& is_string( $term ) && strlen( $term ) <= 512
			&& preg_match( '/[ء-غف-يٱکی]/u', $term );
		$this->terms[] = $active ? $term : null;
		return $response;
	}

	public function end( $response ) {
		array_pop( $this->terms );
		return $response;
	}

	public function match_title( array $clauses, $query ): array {
		global $wpdb;
		$term = end( $this->terms );
		if ( ! $term || $term !== $query->get( 'search' ) || empty( $clauses['where'] ) ) {
			return $clauses;
		}

		// Extend only Woo's own title comparison. Leave SKU, stock, visibility,
		// sorting, counts and paging intact. Unknown Woo SQL stays unchanged.
		$title = $wpdb->posts . '.post_title';
		$original = $title . $wpdb->prepare( ' LIKE %s', '%' . $wpdb->esc_like( $term ) . '%' );
		if ( 1 !== substr_count( $clauses['where'], $original ) ) {
			return $clauses;
		}
		$folded = trim( strtr( $term, self::FOLD ) );
		if ( '' === $folded ) {
			return $clauses;
		}
		// All replacements are fixed character pairs. User input is always
		// bound separately, with literal percent signs and underscores escaped.
		foreach ( self::FOLD as $from => $to ) {
			$title = "REPLACE($title,'$from','$to')";
		}
		$words = preg_split( '/\s+/u', $folded, 6, PREG_SPLIT_NO_EMPTY );
		if ( ! $words ) {
			return $clauses;
		}
		$matches = array();
		foreach ( array_unique( $words ) as $word ) {
			$matches[] = $title . $wpdb->prepare( ' LIKE %s', '%' . $wpdb->esc_like( $word ) . '%' );
		}
		$test = '(' . $original . ' OR (' . implode( ' AND ', $matches ) . '))';
		$clauses['where'] = str_replace( $original, $test, $clauses['where'] );
		return $clauses;
	}
}
