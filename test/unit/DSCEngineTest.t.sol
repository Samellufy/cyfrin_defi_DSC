//SPDX-License-Identifier: MIT

pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";

contract DSCEngineTest is Test {
    DeployDSC deployer;
    DecentralizedStableCoin dsc;
    DSCEngine dsce;
    HelperConfig config;
    address ethUsdPriceFeed;
    address weth;
    address btcUsdPriceFeed;

    address public USER = makeAddr("user");
    uint256 public constant AMOUNT_COLLATERAL = 10 ether;

    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, config) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth, , ) = config
            .activeNetworkConfig();

        ERC20Mock(weth).mint(USER, AMOUNT_COLLATERAL);
    }

    //////////////////////////
    // Constructor Test
    ////////////////////////
    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    function testReversIfTokenLengthDoesntMatchPriceFeedAddressLength() public {
        tokenAddresses.push(weth);
        priceFeedAddresses.push(ethUsdPriceFeed);
        priceFeedAddresses.push(btcUsdPriceFeed);

        vm.expectRevert(
            DSCEngine
                .DSCEngine__TokenAddressAndPriceFeedLengthsDontMatch
                .selector
        );
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
    }

    //////////////////////////
    // Price Test
    /////////////////////////

    function testGetUsdValue() public view {
        uint256 ethAmount = 15e18;
        uint256 expectedUsd = 30000e18;
        uint256 actualUsd = dsce.getUsdValue(weth, ethAmount);
        assertEq(expectedUsd, actualUsd);
    }

    function testGetTokenAmountFromUsd() public view {
        uint256 usdAmount = 100 ether;
        // $2000  /ETH, $100
        uint256 expectedWeth = 0.05 ether;
        uint256 actualWeth = dsce.getTokenAmountFromUsd(weth, usdAmount);
        assertEq(expectedWeth, actualWeth);
    }

    /////////////////////////////
    // Deposit Collateral Test
    ////////////////////////////
    function testRevertIfCollateralZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__MustBeMoreThanZero.selector);
        dsce.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRevertsIfTokenIsNotAllowed() public {
        ERC20Mock ranToken = new ERC20Mock(
            "RAN",
            "RAN",
            USER,
            AMOUNT_COLLATERAL
        );
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NotAnAllowedToken.selector);
        dsce.depositCollateral(address(ranToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    modifier depositedCollateral() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    function testCanDepositCollateralAndGetAccountInfo()
        public
        depositedCollateral
    {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce
            .getAccountInformation(USER);
        uint256 expectedTotalDscMinted = 0;
        uint256 expectedDepositedAmount = dsce.getTokenAmountFromUsd(
            weth,
            collateralValueInUsd
        );
        assertEq(totalDscMinted, expectedTotalDscMinted);
        assertEq(AMOUNT_COLLATERAL, expectedDepositedAmount);
    }

    function testCanRedeemCollateralIfNoDscMinted() public depositedCollateral {
        vm.startPrank(USER);
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL);
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce
            .getAccountInformation(USER);
        assertEq(totalDscMinted, 0);
        assertEq(collateralValueInUsd, 0);
        vm.stopPrank();
    }

    function testMintDscRevertsIfHealthFactorIsBroken()
        public
        depositedCollateral
    {
        // Collateral is 10 WETH. At $2000/WETH, total collateral value is $20,000.
        // Adjusted collateral value at 50% threshold is $10,000.
        // If we try to mint $15,000 of DSC, the health factor is ($10,000 / $15,000) = 0.66.
        // This is below 1.0 (1e18), so it should revert.
        uint256 amountDscToMint = 15000 ether;
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEnginer_BreeaksHealthFactor.selector);
        dsce.mintDSC(amountDscToMint);
        vm.stopPrank();
    }

    function testCanMintDsc() public depositedCollateral {
        vm.startPrank(USER);
        dsce.mintDSC(5000 ether);
        (uint256 totalDscMinted, ) = dsce.getAccountInformation(USER);
        assertEq(totalDscMinted, 5000 ether);
        vm.stopPrank();
    }

    function testBurnDsc() public depositedCollateral {
        vm.startPrank(USER);
        dsce.mintDSC(5000 ether);
        dsc.approve(address(dsce), 5000 ether);
        dsce.burnDSC(5000 ether);
        (uint256 totalDscMinted, ) = dsce.getAccountInformation(USER);
        assertEq(totalDscMinted, 0);
        vm.stopPrank();
    }

    function testRedeemCollateralAndBurnDsc() public depositedCollateral {
        vm.startPrank(USER);
        dsce.mintDSC(5000 ether);
        dsc.approve(address(dsce), 5000 ether);
        dsce.redeemCollateralAndBurnDSC(weth, AMOUNT_COLLATERAL, 5000 ether);
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce
            .getAccountInformation(USER);
        assertEq(totalDscMinted, 0);
        assertEq(collateralValueInUsd, 0);
        vm.stopPrank();
    }

    function testCanLiquidate() public {
        // 1. User deposits 15 WETH collateral and mints 10,000 DSC
        ERC20Mock(weth).mint(USER, 15 ether);
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), 15 ether);
        dsce.depositCollateralAndMintDSC(weth, 15 ether, 10000 ether); // $10,000 DSC
        vm.stopPrank();

        // 2. Price of WETH drops from $2000 to $1000.
        // Collateral is 15 WETH, value is now $15,000.
        // Adjusted collateral value at 50% threshold is $7,500.
        // With $10,000 DSC minted, health factor is $7,500 / $10,000 = 0.75 (insolvent).
        // It should be liquidatable.
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(1000e8);

        // 3. Liquidator attempts to liquidate user
        address liquidator = makeAddr("liquidator");
        ERC20Mock(weth).mint(liquidator, 25 ether);

        vm.startPrank(liquidator);
        ERC20Mock(weth).approve(address(dsce), 25 ether);
        // Liquidator deposits 25 WETH ($25,000) and mints 10,000 DSC
        dsce.depositCollateralAndMintDSC(weth, 25 ether, 10000 ether);
        dsc.approve(address(dsce), 10000 ether);

        // We liquidate the full debt to cover (10,000 DSC) so that the user's remaining debt goes to 0
        // and ending health factor becomes type(uint256).max.
        dsce.liquidate(weth, USER, 10000 ether);
        vm.stopPrank();

        (uint256 userDsc, ) = dsce.getAccountInformation(USER);
        assertEq(userDsc, 0);

        // USER had 15 WETH.
        // Liquidator covered 10,000 DSC debt.
        // WETH price is $1000. WETH to cover = 10,000 / 1000 = 10 WETH.
        // Plus 10% bonus = 1 WETH.
        // Total collateral to redeem = 11 WETH.
        // Remaining user collateral should be 15 WETH - 11 WETH = 4 WETH.
        uint256 remainingUserCollateralValue = dsce
            .getAccountCollateralValueInUsd(USER);
        // At WETH price $1000, 4 WETH is worth $4000.
        assertEq(remainingUserCollateralValue, 4000 ether);
    }
}
