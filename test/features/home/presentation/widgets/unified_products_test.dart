import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';

ProductGridBlock parse(Map<String,dynamic> settings) => HomeBlockModel.fromJson({
  'id':'products', 'type':'product_grid','enabled':true,'data':{'items':<dynamic>[],...settings},
}) as ProductGridBlock;

const product=HomeProductItem(id:14,name:'Kids outfit',imageUrl:'',price:'1085',regularPrice:null,
  currencyCode:'EGP',currencySymbol:'EGP',inStock:true,badge:null,rating:0,reviewCount:0,
  discountPercent:0,action:HomeAction(type:'product',value:'14'));

void main(){
  test('old grid remains vertical and new settings validate',(){
    expect(parse({}).layout,'grid');
    expect(parse({'layout':'carousel','item_width':164.5}).itemWidth,164.5);
    for(final value in ['horizontal','',false]){
      expect(()=>parse({'layout':value}),throwsFormatException);
    }
    for(final value in [109,261,'not a number']){
      expect(()=>parse({'item_width':value}),throwsFormatException);
    }
  });
  for(final shared in [false,true]){
    for(final direction in [TextDirection.ltr,TextDirection.rtl]){
      for(final width in [320.0,390.0,430.0]){
        testWidgets('unified row preserves card actions $shared $direction $width',(tester)async{
          tester.view.physicalSize=Size(width,900);tester.view.devicePixelRatio=1;
          addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
          HomeAction? tapped;
          await tester.pumpWidget(ProviderScope(overrides:[
            sharedProductCardProvider.overrideWithValue(shared ? const CmsPageComponent(
              id:'grid',type:'product_grid',enabled:true,settings:{'card_style':'outlined',
              'card_radius':9,'image_ratio':1,'show_wishlist':false,'quick_add_enabled':false}) : null),
          ],child:MaterialApp(home:Directionality(textDirection:direction,child:Scaffold(body:
            ProductGridBlockWidget(block:const ProductGridBlock(id:'p',enabled:true,
              title:'Products',subtitle:null,items:[product,product,product],columns:2,
              layout:'carousel',itemWidth:164.5,showViewAll:false,viewAllLabel:null,
              viewAllAction:null,cardStyle:'outlined',imageRatio:1,cardRadius:9,
              cardOutlineWidth:.75,cardOutlineColor:'#A1CCC4',showName:true,showPrice:true,
              showRegularPrice:true,showBadge:false,showRating:false,quickAddEnabled:false),
              onAction:(a)=>tapped=a),
          )))));
          await tester.pumpAndSettle();
          expect(tester.takeException(),isNull);
          final adapter=tester.widget<ProductCarouselBlockWidget>(find.byType(ProductCarouselBlockWidget)).block;
          expect(adapter.itemWidth,164.5);expect(adapter.cardOutlineWidth,.75);
          expect(adapter.cardOutlineColor,'#A1CCC4');expect(adapter.quickAddEnabled,false);
          final row=tester.widget<ListView>(find.byType(ListView));expect(row.scrollDirection,Axis.horizontal);
          await tester.tap(find.text('Kids outfit').first);await tester.pump();
          expect(tapped?.value,'14');
          expect(tester.takeException(),isNull);
        });
      }
    }
  }
}
